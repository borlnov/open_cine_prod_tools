// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_text_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_board_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_board_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// The production mode's bloc, receiving another replica's changes from a stream of the test.
class _Bloc extends OcptProductionBloc {
  /// The stream the changes arrive on.
  final applied = StreamController<OcptAppliedChanges>.broadcast();

  /// Get the test's own stream.
  @override
  Stream<OcptAppliedChanges>? get appliedChangesSource => applied.stream;

  /// Class constructor
  _Bloc() : super(now: () => DateTime(2026, 4, 12, 10));

  /// Close the stream, then the bloc.
  @override
  Future<void> close() async {
    await applied.close();
    return super.close();
  }
}

/// Run the tests of the board's drags and writes.
void main() {
  final harness = ProductionHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Wait until [isDone] answers true, for at most ten seconds.
  Future<void> until(bool Function() isDone) async {
    for (var attempt = 0; attempt < 1000 && !isDone(); attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(isDone(), isTrue);
  }

  /// Build the mode's blocs once it has read the project.
  Future<({_Bloc mode, OcptProductionBoardBloc board})> load() async {
    final mode = _Bloc();
    addTearDown(mode.close);
    await until(
      () =>
          !mode.state.isLoading &&
          (mode.state.isPreviewingVersion || mode.state.workingCopy != null),
    );
    final board = OcptProductionBoardBloc(modeBloc: mode);
    addTearDown(board.close);
    return (mode: mode, board: board);
  }

  /// Seed a task running from 1 to 11 April, and return its id.
  Future<String> seedScout() => harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 11));

  /// Count, from now on, the updates made to the tasks.
  Future<Future<int> Function()> countUpdates() async {
    await harness.database.customStatement("CREATE TABLE written (id TEXT)");
    await harness.database.customStatement(
      "CREATE TRIGGER count_tasks AFTER UPDATE ON tasks "
      "BEGIN INSERT INTO written VALUES (new.id); END",
    );
    return () async => (await harness.database.customSelect("SELECT id FROM written").get()).length;
  }

  /// Tell whether [state] holds nothing of a drag or of a write.
  bool isIdle(OcptProductionBoardState state) =>
      state.draggedTaskId == null && state.heldStatuses.isEmpty;

  test("a drop writes the status once, the card never going back", () async {
    final taskId = await seedScout();
    final blocs = await load();
    final updates = await countUpdates();
    final shown = <OcptTaskStatus>[];
    final subscription = blocs.board.stream.listen(
      (state) => shown.add(state.shownPlanOf(blocs.mode.state.plan).tasks.single.status),
    );
    addTearDown(subscription.cancel);

    blocs.board
      ..add(OcptProductionCardTakenEvent(taskId: taskId))
      ..add(OcptProductionCardDroppedEvent(taskId: taskId, status: OcptTaskStatus.done));
    await until(
      () =>
          isIdle(blocs.board.state) &&
          blocs.mode.state.plan.tasks.single.status == OcptTaskStatus.done,
    );

    expect((await harness.readPlan()).tasks.single.status, OcptTaskStatus.done);
    expect(await updates(), 1);
    expect(shown.skip(1), everyElement(OcptTaskStatus.done));
  });

  test("its own column, no column and a cancelled drag write nothing", () async {
    final taskId = await seedScout();
    final blocs = await load();
    final updates = await countUpdates();

    blocs.board
      ..add(OcptProductionCardTakenEvent(taskId: taskId))
      ..add(OcptProductionCardDroppedEvent(taskId: taskId, status: OcptTaskStatus.toDo))
      ..add(OcptProductionCardTakenEvent(taskId: taskId))
      ..add(OcptProductionCardDroppedEvent(taskId: taskId, status: null))
      ..add(OcptProductionCardTakenEvent(taskId: taskId))
      ..add(OcptProductionCardDragCancelledEvent(taskId: taskId))
      ..add(OcptProductionCardDroppedEvent(taskId: taskId, status: OcptTaskStatus.done));
    await until(() => isIdle(blocs.board.state));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(await updates(), 0);
  });

  test("a failed write puts the card back and is told", () async {
    final taskId = await seedScout();
    final blocs = await load();
    await harness.database.customStatement(
      "CREATE TRIGGER refuse BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT, 'no'); END",
    );

    blocs.board.add(
      OcptProductionCardMoveRequestedEvent(taskId: taskId, status: OcptTaskStatus.done),
    );
    await until(() => blocs.mode.state.hasWriteError && isIdle(blocs.board.state));

    expect(
      blocs.board.state.shownPlanOf(blocs.mode.state.plan).tasks.single.status,
      OcptTaskStatus.toDo,
    );
  });

  test("a change read during a drag keeps it, unless its task is gone", () async {
    final taskId = await seedScout();
    final blocs = await load();
    final updates = await countUpdates();
    blocs.board.add(OcptProductionCardTakenEvent(taskId: taskId));
    await until(() => blocs.board.state.draggedTaskId == taskId);

    await harness.seedMilestone("Elsewhere", DateTime(2026, 6));
    blocs.mode.applied.add(const OcptAppliedChanges(tableNames: {"milestones"}, screenplayIds: {}));
    await until(() => blocs.mode.state.plan.milestones.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(blocs.board.state.draggedTaskId, taskId);

    await harness.projectsManager.productionService
        .deleteTask(database: harness.database, taskId: taskId)
        .okOrFail;
    final written = await updates();
    blocs.mode.applied.add(const OcptAppliedChanges(tableNames: {"tasks"}, screenplayIds: {}));
    await until(() => blocs.board.state.draggedTaskId == null);
    blocs.board.add(OcptProductionCardDroppedEvent(taskId: taskId, status: OcptTaskStatus.done));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(await updates(), written);
  });

  test("a preview takes no drag and no move", () async {
    final taskId = await seedScout();
    final version = await harness.projectsManager
        .createProjectVersion(name: "First", note: "")
        .valueOrFail;
    final preview = await harness.projectsManager.previewVersion(version.id);
    expect(preview.status.isSuccess, isTrue);
    final blocs = await load();

    blocs.board
      ..add(OcptProductionCardTakenEvent(taskId: taskId))
      ..add(OcptProductionCardMoveRequestedEvent(taskId: taskId, status: OcptTaskStatus.done));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(isIdle(blocs.board.state), isTrue);
    expect(blocs.mode.state.hasWriteError, isFalse);
  });

  test("a move keeps what was typed in the sheet", () async {
    final taskId = await seedScout();
    final blocs = await load();
    final inspector = OcptProductionInspectorBloc(modeBloc: blocs.mode);
    addTearDown(inspector.close);
    inspector.add(
      OcptProductionTextChangedEvent(
        rowId: taskId,
        field: OcptProductionTextField.taskTitle,
        rawValue: "Typed",
      ),
    );
    await until(() => inspector.state.pendingFieldEdits.isNotEmpty);

    blocs.board.add(
      OcptProductionCardMoveRequestedEvent(taskId: taskId, status: OcptTaskStatus.inProgress),
    );
    await until(() => blocs.mode.state.plan.tasks.single.status == OcptTaskStatus.inProgress);

    expect(inspector.state.pendingFieldEdits.values, ["Typed"]);
    await blocs.mode.flushPendingFieldEdits();
    final task = (await harness.readPlan()).tasks.single;
    expect((task.title, task.status), ("Typed", OcptTaskStatus.inProgress));
  });

  test("a second card is not taken while one is held", () async {
    final scout = await seedScout();
    final far = await harness.seedTask("Far", DateTime(2026, 4, 2), DateTime(2026, 4, 3));
    final blocs = await load();

    blocs.board
      ..add(OcptProductionCardTakenEvent(taskId: scout))
      ..add(OcptProductionCardTakenEvent(taskId: far))
      ..add(OcptProductionCardDroppedEvent(taskId: far, status: OcptTaskStatus.inProgress))
      ..add(OcptProductionCardDragCancelledEvent(taskId: far))
      ..add(OcptProductionCardDroppedEvent(taskId: scout, status: OcptTaskStatus.done));
    await until(
      () =>
          isIdle(blocs.board.state) &&
          blocs.mode.state.plan.tasks.any((task) => task.status != OcptTaskStatus.toDo),
    );

    final plan = await harness.readPlan();
    final statuses = {for (final task in plan.tasks) task.id: task.status};
    expect(statuses, {scout: OcptTaskStatus.done, far: OcptTaskStatus.toDo});
  });
}
