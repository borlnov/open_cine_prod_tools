// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_text_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';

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

/// Run the tests of the writes made from the production mode's sheets.
void main() {
  final harness = ProductionHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Wait for the first state of [bloc] matching [test], the current one included.
  Future<OcptProductionState> stateWhere(
    OcptProductionBloc bloc,
    bool Function(OcptProductionState state) test,
  ) async => test(bloc.state)
      ? bloc.state
      : await bloc.stream.firstWhere(test).timeout(const Duration(seconds: 10));

  /// Build the two blocs, the pause before a typed text is written being [debounce].
  Future<({_Bloc mode, OcptProductionInspectorBloc inspector})> load({
    Duration debounce = const Duration(minutes: 5),
  }) async {
    final mode = _Bloc();
    addTearDown(mode.close);
    await stateWhere(mode, (state) => !state.isLoading && state.workingCopy != null);
    final inspector = OcptProductionInspectorBloc(modeBloc: mode, fieldEditDebounce: debounce);
    addTearDown(inspector.close);
    return (mode: mode, inspector: inspector);
  }

  /// Wait until [isDone] answers true, for at most ten seconds.
  Future<void> until(Future<bool> Function() isDone) async {
    for (var attempt = 0; attempt < 1000 && !await isDone(); attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(await isDone(), isTrue);
  }

  /// Seed a task running from 1 to 11 April, and return its id.
  Future<String> seedScout() => harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 11));

  /// Build the event typing [value] into [field] of [rowId].
  OcptProductionTextChangedEvent typed(String rowId, OcptProductionTextField field, String value) =>
      OcptProductionTextChangedEvent(rowId: rowId, field: field, rawValue: value);

  /// Make the database refuse to change [table].
  Future<void> refuse(String table, {String verb = "UPDATE"}) => harness.database.customStatement(
    "CREATE TRIGGER refuse_$table BEFORE $verb ON $table BEGIN SELECT RAISE(ABORT, 'no'); END",
  );

  test("each typed field is written once the pause is over", () async {
    final taskId = await seedScout();
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 5));
    final blocs = await load(debounce: const Duration(milliseconds: 20));

    blocs.inspector
      ..add(typed(taskId, OcptProductionTextField.taskTitle, "Sco"))
      ..add(typed(taskId, OcptProductionTextField.taskTitle, "Scouting"))
      ..add(typed(taskId, OcptProductionTextField.taskDescription, "The harbour"))
      ..add(typed(milestoneId, OcptProductionTextField.milestoneName, "Shooting"))
      ..add(typed(milestoneId, OcptProductionTextField.milestoneDescription, "Three weeks"));
    await until(
      () async =>
          blocs.inspector.state.pendingFieldEdits.isEmpty &&
          blocs.mode.state.plan.tasks.single.title == "Scouting",
    );

    final plan = await harness.readPlan();
    expect(plan.tasks.single.title, "Scouting");
    expect(plan.tasks.single.description, "The harbour");
    expect(plan.milestones.single.name, "Shooting");
    expect(plan.milestones.single.description, "Three weeks");
    expect(blocs.mode.state.plan, plan);
  });

  test("selecting another task, changing view or tab writes what was typed", () async {
    final taskId = await seedScout();
    final otherId = await harness.seedTask("Cast", DateTime(2026, 4), DateTime(2026, 4, 11));
    final blocs = await load();

    blocs.inspector.add(typed(taskId, OcptProductionTextField.taskTitle, "One"));
    blocs.mode.add(OcptProductionTaskSelectedEvent(taskId: otherId));
    await stateWhere(blocs.mode, (state) => state.selection != null);
    expect(blocs.mode.state.plan.tasks.map((task) => task.title), contains("One"));

    blocs.inspector.add(typed(taskId, OcptProductionTextField.taskTitle, "Two"));
    blocs.mode.add(const OcptProductionViewSelectedEvent(view: OcptProductionView.board));
    await stateWhere(blocs.mode, (state) => state.view == OcptProductionView.board);
    expect(blocs.mode.state.plan.tasks.map((task) => task.title), contains("Two"));

    blocs.inspector.add(typed(taskId, OcptProductionTextField.taskTitle, "Three"));
    blocs.mode.add(
      const OcptProductionRightDockTabSelectedEvent(tab: OcptProductionRightDockTab.versions),
    );
    await stateWhere(
      blocs.mode,
      (state) => state.rightDockTab == OcptProductionRightDockTab.versions,
    );
    expect(blocs.mode.state.plan.tasks.map((task) => task.title), contains("Three"));
  });

  test("leaving the tree writes what was typed", () async {
    final taskId = await seedScout();
    final blocs = await load();
    blocs.inspector.add(typed(taskId, OcptProductionTextField.taskTitle, "Left"));
    await until(() async => blocs.inspector.state.pendingFieldEdits.isNotEmpty);

    await blocs.mode.flushPendingFieldEdits();

    expect((await harness.readPlan()).tasks.single.title, "Left");
  });

  test("a change read while typing keeps what was typed", () async {
    final taskId = await seedScout();
    final blocs = await load();
    blocs.inspector.add(typed(taskId, OcptProductionTextField.taskTitle, "Typed here"));
    await until(() async => blocs.inspector.state.pendingFieldEdits.isNotEmpty);

    await harness.projectsManager.productionService
        .createMilestone(database: harness.database, date: DateTime(2026, 5))
        .then((result) => expect(result.isError, isFalse));
    blocs.mode.applied.add(const OcptAppliedChanges(tableNames: {"milestones"}, screenplayIds: {}));
    await stateWhere(blocs.mode, (state) => state.plan.milestones.isNotEmpty);

    expect(
      blocs.inspector.state.textOf(taskId, OcptProductionTextField.taskTitle, "Scout"),
      "Typed here",
    );
  });

  test("a failed write keeps the text and is told", () async {
    final taskId = await seedScout();
    final blocs = await load(debounce: const Duration(milliseconds: 20));
    await refuse("tasks");

    blocs.inspector.add(typed(taskId, OcptProductionTextField.taskTitle, "Refused"));
    await stateWhere(blocs.mode, (state) => state.hasWriteError);

    expect(blocs.inspector.state.pendingFieldEdits.values, ["Refused"]);
    await harness.database.customStatement("DROP TRIGGER refuse_tasks");
    await blocs.mode.flushPendingFieldEdits();
    expect((await harness.readPlan()).tasks.single.title, "Refused");
  });

  test("a failed pick is told", () async {
    final taskId = await seedScout();
    final blocs = await load();
    await refuse("tasks");

    blocs.inspector.add(
      OcptProductionTaskStatusChangedEvent(taskId: taskId, status: OcptTaskStatus.done),
    );
    await stateWhere(blocs.mode, (state) => state.hasWriteError);
    blocs.mode.add(const OcptProductionWriteErrorDismissedEvent());
    await stateWhere(blocs.mode, (state) => !state.hasWriteError);
  });

  test("a failed creation is told and selects nothing", () async {
    final blocs = await load();
    await refuse("milestones", verb: "INSERT");

    blocs.inspector.add(const OcptProductionMilestoneCreationRequestedEvent(name: "New"));
    await stateWhere(blocs.mode, (state) => state.hasWriteError);

    expect(blocs.mode.state.selection, isNull);
  });

  test("status, dates and milestone are written at once", () async {
    final taskId = await seedScout();
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 5));
    final blocs = await load();

    blocs.inspector.add(
      OcptProductionTaskStatusChangedEvent(taskId: taskId, status: OcptTaskStatus.inProgress),
    );
    await until(
      () async => (await harness.readPlan()).tasks.single.status == OcptTaskStatus.inProgress,
    );
    blocs.inspector.add(
      OcptProductionTaskMilestoneChangedEvent(taskId: taskId, milestoneId: milestoneId),
    );
    await until(() async => (await harness.readPlan()).tasks.single.milestoneId == milestoneId);
    blocs.inspector.add(
      OcptProductionMilestoneDateChangedEvent(milestoneId: milestoneId, date: DateTime(2026, 6)),
    );
    await until(() async => (await harness.readPlan()).milestones.single.date == DateTime(2026, 6));
  });

  test("a start after the deadline pushes it, and a deadline before the start pulls it", () async {
    final taskId = await seedScout();
    final blocs = await load();

    blocs.inspector.add(
      OcptProductionTaskStartChangedEvent(taskId: taskId, startDate: DateTime(2026, 4, 20)),
    );
    await stateWhere(
      blocs.mode,
      (state) => state.plan.tasks.single.startDate == DateTime(2026, 4, 20),
    );
    expect(blocs.mode.state.plan.tasks.single.deadline, DateTime(2026, 4, 20));

    blocs.inspector.add(
      OcptProductionTaskDeadlineChangedEvent(taskId: taskId, deadline: DateTime(2026, 4, 5)),
    );
    await stateWhere(
      blocs.mode,
      (state) => state.plan.tasks.single.deadline == DateTime(2026, 4, 5),
    );
    expect(blocs.mode.state.plan.tasks.single.startDate, DateTime(2026, 4, 5));
  });

  test("people are put on a task and taken off", () async {
    final taskId = await seedScout();
    final personId = await harness.seedPerson("Ada");
    final blocs = await load();

    blocs.inspector.add(OcptProductionPersonAssignedEvent(taskId: taskId, personId: personId));
    await stateWhere(blocs.mode, (state) => state.plan.tasks.single.assigneeIds.isNotEmpty);
    blocs.inspector.add(OcptProductionPersonUnassignedEvent(taskId: taskId, personId: personId));
    await stateWhere(blocs.mode, (state) => state.plan.tasks.single.assigneeIds.isEmpty);
  });

  test("a task created for a milestone goes under it", () async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 4, 14));
    final blocs = await load();

    blocs.inspector.add(
      OcptProductionTaskCreationRequestedEvent(title: "New", milestoneId: milestoneId),
    );
    await stateWhere(blocs.mode, (state) => state.selectedTask != null);

    final task = blocs.mode.state.selectedTask!;
    expect(task.milestoneId, milestoneId);
    expect(task.deadline, DateTime(2026, 4, 14));
  });

  test("deleting the row shown drops what was typed and closes the sheet", () async {
    final taskId = await seedScout();
    final blocs = await load();
    blocs.mode.add(OcptProductionTaskSelectedEvent(taskId: taskId));
    await stateWhere(blocs.mode, (state) => state.selection != null);
    blocs.inspector.add(typed(taskId, OcptProductionTextField.taskTitle, "Gone"));

    blocs.inspector.add(OcptProductionTaskDeletionConfirmedEvent(taskId: taskId));
    await stateWhere(blocs.mode, (state) => state.rightDockTab == null);
    await until(() async => blocs.inspector.state.pendingFieldEdits.isEmpty);

    expect(blocs.mode.state.selection, isNull);
    expect((await harness.readPlan()).tasks, isEmpty);
    expect(blocs.mode.state.selection, isNot(OcptProductionTaskSelection(taskId)));
  });
}
