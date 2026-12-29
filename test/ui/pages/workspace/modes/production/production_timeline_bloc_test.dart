// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_drag_handle.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_text_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_state.dart';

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

/// Run the tests of the timeline's gestures and writes.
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
  Future<({_Bloc mode, OcptProductionTimelineBloc timeline})> load() async {
    final mode = _Bloc();
    addTearDown(mode.close);
    await until(
      () =>
          !mode.state.isLoading &&
          (mode.state.isPreviewingVersion || mode.state.workingCopy != null),
    );
    final timeline = OcptProductionTimelineBloc(modeBloc: mode);
    addTearDown(timeline.close);
    return (mode: mode, timeline: timeline);
  }

  /// Seed a task running from 1 to 11 April, and return its id.
  Future<String> seedScout() => harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 11));

  /// Count, from now on, the updates made to [table].
  Future<Future<int> Function()> countUpdates(String table) async {
    await harness.database.customStatement("CREATE TABLE written_$table (id TEXT)");
    await harness.database.customStatement(
      "CREATE TRIGGER count_$table AFTER UPDATE ON $table "
      "BEGIN INSERT INTO written_$table VALUES (new.id); END",
    );
    return () async =>
        (await harness.database.customSelect("SELECT id FROM written_$table").get()).length;
  }

  /// Build the event taking hold of the task [taskId] by [handle].
  OcptProductionDragStartedEvent take(
    String taskId, [
    OcptProductionDragHandle handle = OcptProductionDragHandle.move,
  ]) => OcptProductionDragStartedEvent(rowId: taskId, isMilestone: false, handle: handle);

  /// Tell whether [state] holds nothing of a gesture.
  bool isIdle(OcptProductionTimelineState state) => state.drag == null && state.heldDates.isEmpty;

  test("a drop writes both dates once, and the bar stays until the plan is read", () async {
    final taskId = await seedScout();
    final blocs = await load();
    final updates = await countUpdates("tasks");
    final previews = <DateTime?>[];
    final subscription = blocs.timeline.stream.listen((state) {
      previews.add(state.previewOf(taskId)?.start ?? blocs.mode.state.plan.tasks.single.startDate);
    });
    addTearDown(subscription.cancel);

    blocs.timeline
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 2))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 3))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId));
    await until(
      () =>
          isIdle(blocs.timeline.state) &&
          blocs.mode.state.plan.tasks.single.startDate == DateTime(2026, 4, 4),
    );

    final task = (await harness.readPlan()).tasks.single;
    expect((task.startDate, task.deadline), (DateTime(2026, 4, 4), DateTime(2026, 4, 14)));
    expect(await updates(), 1);
    // Never back to where it was taken.
    expect(previews.skip(2), everyElement(DateTime(2026, 4, 4)));
  });

  test("a drop on the same day, and a cancelled gesture, write nothing", () async {
    final taskId = await seedScout();
    final blocs = await load();
    final updates = await countUpdates("tasks");

    blocs.timeline
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 2))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 0))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId))
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 5))
      ..add(OcptProductionDragCancelledEvent(rowId: taskId))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId));
    await until(() => isIdle(blocs.timeline.state));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(await updates(), 0);
  });

  test("an edge stops at one day", () async {
    final taskId = await seedScout();
    final blocs = await load();

    blocs.timeline
      ..add(take(taskId, OcptProductionDragHandle.start))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 30))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId));
    await until(() => blocs.mode.state.plan.tasks.single.startDate == DateTime(2026, 4, 11));
    expect(blocs.mode.state.plan.tasks.single.deadline, DateTime(2026, 4, 11));
  });

  test("a milestone moves alone", () async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 5));
    await harness.seedTask(
      "Cast",
      DateTime(2026, 4),
      DateTime(2026, 4, 11),
      milestoneId: milestoneId,
    );
    final blocs = await load();

    blocs.timeline
      ..add(
        OcptProductionDragStartedEvent(
          rowId: milestoneId,
          isMilestone: true,
          handle: OcptProductionDragHandle.move,
        ),
      )
      ..add(OcptProductionDragMovedEvent(rowId: milestoneId, days: -3))
      ..add(OcptProductionDragDroppedEvent(rowId: milestoneId));
    await until(() => blocs.mode.state.plan.milestones.single.date == DateTime(2026, 4, 28));

    expect((await harness.readPlan()).tasks.single.deadline, DateTime(2026, 4, 11));
  });

  test("a failed write puts the bar back and is told", () async {
    final taskId = await seedScout();
    final blocs = await load();
    await harness.database.customStatement(
      "CREATE TRIGGER refuse BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT, 'no'); END",
    );

    blocs.timeline
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 3))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId));
    await until(() => blocs.mode.state.hasWriteError && isIdle(blocs.timeline.state));

    expect(blocs.mode.state.plan.tasks.single.startDate, DateTime(2026, 4));
  });

  test("keyboard steps add up, each written", () async {
    final taskId = await seedScout();
    final blocs = await load();
    OcptProductionNudgedEvent nudge(OcptProductionDragHandle handle) =>
        OcptProductionNudgedEvent(rowId: taskId, isMilestone: false, handle: handle, days: 1);

    blocs.timeline
      ..add(nudge(OcptProductionDragHandle.move))
      ..add(nudge(OcptProductionDragHandle.move))
      ..add(nudge(OcptProductionDragHandle.deadline));
    await until(
      () =>
          isIdle(blocs.timeline.state) &&
          blocs.mode.state.plan.tasks.single.deadline == DateTime(2026, 4, 14),
    );

    expect((await harness.readPlan()).tasks.single.startDate, DateTime(2026, 4, 3));
  });

  test("a change read during a gesture keeps it, unless its row is gone", () async {
    final taskId = await seedScout();
    final blocs = await load();
    blocs.timeline
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 3));
    await until(() => blocs.timeline.state.drag?.dates.start == DateTime(2026, 4, 4));

    await harness.seedMilestone("Elsewhere", DateTime(2026, 6));
    blocs.mode.applied.add(const OcptAppliedChanges(tableNames: {"milestones"}, screenplayIds: {}));
    await until(() => blocs.mode.state.plan.milestones.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(blocs.timeline.state.drag?.dates.start, DateTime(2026, 4, 4));

    await harness.projectsManager.productionService
        .deleteTask(database: harness.database, taskId: taskId)
        .okOrFail;
    blocs.mode.applied.add(const OcptAppliedChanges(tableNames: {"tasks"}, screenplayIds: {}));
    await until(() => blocs.timeline.state.drag == null);
    blocs.timeline.add(OcptProductionDragDroppedEvent(rowId: taskId));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await harness.readPlan()).tasks, isEmpty);
  });

  test("a preview takes no gesture and no step", () async {
    final taskId = await seedScout();
    final version = await harness.projectsManager
        .createProjectVersion(name: "First", note: "")
        .valueOrFail;
    final preview = await harness.projectsManager.previewVersion(version.id);
    expect(preview.status.isSuccess, isTrue);
    final blocs = await load();

    blocs.timeline
      ..add(take(taskId))
      ..add(
        OcptProductionNudgedEvent(
          rowId: taskId,
          isMilestone: false,
          handle: OcptProductionDragHandle.move,
          days: 1,
        ),
      )
      ..add(const OcptProductionFoldToggledEvent(milestoneId: null));
    await until(() => blocs.timeline.state.collapsedMilestoneIds.isNotEmpty);

    expect(isIdle(blocs.timeline.state), isTrue);
    expect(blocs.mode.state.hasWriteError, isFalse);
  });

  test("a drag keeps what was typed in the sheet", () async {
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

    blocs.timeline
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 1))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId));
    await until(() => blocs.mode.state.plan.tasks.single.startDate == DateTime(2026, 4, 2));

    expect(inspector.state.pendingFieldEdits.values, ["Typed"]);
    await blocs.mode.flushPendingFieldEdits();
    final task = (await harness.readPlan()).tasks.single;
    expect((task.title, task.startDate), ("Typed", DateTime(2026, 4, 2)));
  });

  test("a task created in a folded group unfolds it", () async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 5));
    final blocs = await load();
    final inspector = OcptProductionInspectorBloc(modeBloc: blocs.mode);
    addTearDown(inspector.close);
    blocs.timeline.add(OcptProductionFoldToggledEvent(milestoneId: milestoneId));
    await until(() => blocs.timeline.state.collapsedMilestoneIds.contains(milestoneId));

    inspector.add(OcptProductionTaskCreationRequestedEvent(title: "New", milestoneId: milestoneId));
    await until(() => blocs.timeline.state.collapsedMilestoneIds.isEmpty);
    expect(blocs.mode.state.selectedTask?.title, "New");
  });

  test("a second row is not taken while one is held", () async {
    final scout = await seedScout();
    final far = await harness.seedTask("Far", DateTime(2026, 4, 2), DateTime(2026, 4, 3));
    final blocs = await load();

    blocs.timeline
      ..add(take(scout))
      ..add(take(far))
      ..add(const OcptProductionFoldToggledEvent(milestoneId: null));
    await until(() => blocs.timeline.state.collapsedMilestoneIds.isNotEmpty);

    expect(blocs.timeline.state.drag?.rowId, scout);
  });

  test("a bar taken again before its write is read back starts from the dates dropped", () async {
    final taskId = await seedScout();
    final blocs = await load();

    blocs.timeline
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 3))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId))
      ..add(take(taskId))
      ..add(OcptProductionDragMovedEvent(rowId: taskId, days: 1))
      ..add(OcptProductionDragDroppedEvent(rowId: taskId));
    await until(
      () =>
          isIdle(blocs.timeline.state) &&
          blocs.mode.state.plan.tasks.single.startDate != DateTime(2026, 4),
    );

    final task = (await harness.readPlan()).tasks.single;
    expect((task.startDate, task.deadline), (DateTime(2026, 4, 5), DateTime(2026, 4, 15)));
  });
}
