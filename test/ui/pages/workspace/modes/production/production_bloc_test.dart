// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_selection_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';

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
  _Bloc({super.now, super.appLifeCycleManager});

  /// Close the stream, then the bloc.
  @override
  Future<void> close() async {
    await applied.close();
    return super.close();
  }
}

/// An app life cycle manager whose states a test pushes through [emit].
class _LifeCycle extends AppLifeCycleManager {
  /// The controller [lifeCycleStream] comes from.
  final StreamController<AppLifecycleState?> _controller = StreamController.broadcast();

  /// Get the test's own stream.
  @override
  Stream<AppLifecycleState?> get lifeCycleStream => _controller.stream;

  /// Tell the listeners the app is now in [state].
  void emit(AppLifecycleState state) => _controller.add(state);
}

/// Run the tests of the production mode's bloc.
void main() {
  final harness = ProductionHarness();
  var clock = DateTime(2026, 4, 12, 10);

  setUpAll(harness.setUpAll);
  setUp(() async {
    clock = DateTime(2026, 4, 12, 10);
    await harness.setUp();
  });
  tearDown(harness.tearDown);

  /// Wait for the first state of [bloc] matching [test], the current one included.
  Future<OcptProductionState> stateWhere(
    OcptProductionBloc bloc,
    bool Function(OcptProductionState state) test,
  ) async => test(bloc.state)
      ? bloc.state
      : await bloc.stream.firstWhere(test).timeout(const Duration(seconds: 10));

  /// Build a bloc and wait for it to be loaded.
  Future<_Bloc> load({AppLifeCycleManager? lifeCycle}) async {
    final bloc = _Bloc(now: () => clock, appLifeCycleManager: lifeCycle);
    addTearDown(bloc.close);
    // The working copy is read once the plan is: waiting for it leaves nothing reading the project
    // as it is closed.
    await stateWhere(bloc, (state) => !state.isLoading && state.workingCopy != null);
    return bloc;
  }

  test("loads the plan, the people and today", () async {
    await harness.seedMilestone("Shoot", DateTime(2026, 5));
    final taskId = await harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 11));
    final personId = await harness.seedPerson("Ada");
    await harness.projectsManager.productionService
        .assignPerson(database: harness.database, taskId: taskId, personId: personId)
        .okOrFail;

    final state = (await load()).state;

    expect(state.title, "My Movie");
    expect(state.today, DateTime(2026, 4, 12));
    expect(state.view, OcptProductionView.timeline);
    expect(state.plan.tasks.single.title, "Scout");
    expect(state.lateCount, 1);
    expect(state.doneCount, 0);
    expect(state.nextMilestone!.name, "Shoot");
    expect([for (final person in state.assignees) person.id], [personId]);
    expect(state.filter, const OcptProductionEveryoneFilter());
  });

  test("remembers the view and the zoom", () async {
    final bloc = await load();

    bloc
      ..add(const OcptProductionViewSelectedEvent(view: OcptProductionView.board))
      ..add(const OcptProductionZoomSelectedEvent(zoom: OcptProductionZoom.months));
    await stateWhere(bloc, (state) => state.zoom == OcptProductionZoom.months);
    final again = await load();

    expect(again.state.view, OcptProductionView.board);
    expect(again.state.zoom, OcptProductionZoom.months);
  });

  test("a change from another device is read", () async {
    final bloc = await load();
    await harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 20));

    bloc.applied.add(const OcptAppliedChanges(tableNames: {"tasks"}, screenplayIds: {}));
    final state = await stateWhere(bloc, (state) => state.plan.tasks.isNotEmpty);

    expect(state.reloadEpoch, greaterThan(0));
  });

  test("selecting opens the inspector, and a task deleted elsewhere empties it", () async {
    final taskId = await harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 20));
    final bloc = await load();

    bloc.add(OcptProductionTaskSelectedEvent(taskId: taskId));
    var state = await stateWhere(bloc, (state) => state.selection != null);
    expect(state.selection, OcptProductionTaskSelection(taskId));
    expect(state.rightDockTab, OcptProductionRightDockTab.inspector);
    expect(state.selectedTask!.title, "Scout");
    final epoch = state.selectionEpoch;

    await harness.projectsManager.productionService
        .deleteTask(database: harness.database, taskId: taskId)
        .okOrFail;
    bloc.applied.add(const OcptAppliedChanges(tableNames: {"tasks"}, screenplayIds: {}));
    state = await stateWhere(bloc, (state) => state.plan.tasks.isEmpty);

    expect(state.selection, isNull);
    expect(state.selectionEpoch, greaterThan(epoch));
    expect(state.selectionCause, OcptProductionSelectionCause.reconciled);
  });

  test("a filtered person with no task left filters nothing any more", () async {
    final taskId = await harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 20));
    final personId = await harness.seedPerson("Ada");
    await harness.projectsManager.productionService
        .assignPerson(database: harness.database, taskId: taskId, personId: personId)
        .okOrFail;
    final bloc = await load();
    bloc.add(OcptProductionFilterSelectedEvent(filter: OcptProductionAssigneeFilter(personId)));
    await stateWhere(bloc, (state) => state.filter is OcptProductionAssigneeFilter);

    await harness.projectsManager.productionService
        .unassignPerson(database: harness.database, taskId: taskId, personId: personId)
        .okOrFail;
    await bloc.reload({OcptProductionReloadScope.plan});

    expect(bloc.state.filter, const OcptProductionEveryoneFilter());
  });

  test("passing midnight makes a task late", () async {
    await harness.seedTask("Scout", DateTime(2026, 4), DateTime(2026, 4, 12));
    clock = DateTime(2026, 4, 12, 23, 59, 59, 800);
    final bloc = await load();
    expect(bloc.state.lateCount, 0);

    clock = DateTime(2026, 4, 13, 0, 0, 1);
    final state = await stateWhere(bloc, (state) => state.lateCount == 1);

    expect(state.today, DateTime(2026, 4, 13));
  });

  test("creating a task selects it, under today's dates, and lifts the filter", () async {
    final bloc = await load();
    final inspector = OcptProductionInspectorBloc(modeBloc: bloc);
    addTearDown(inspector.close);
    bloc.add(const OcptProductionFilterSelectedEvent(filter: OcptProductionAssigneeFilter("x")));
    await stateWhere(bloc, (state) => state.filter is OcptProductionAssigneeFilter);

    inspector.add(const OcptProductionTaskCreationRequestedEvent(title: "New task"));
    final state = await stateWhere(bloc, (state) => state.selection != null);

    final task = (await harness.readPlan()).tasks.single;
    expect(state.selection, OcptProductionTaskSelection(task.id));
    expect(state.selectionCause, OcptProductionSelectionCause.created);
    expect(state.filter, const OcptProductionEveryoneFilter());
    expect(task.title, "New task");
    expect(task.startDate, DateTime(2026, 4, 12));
    expect(task.deadline, DateTime(2026, 4, 18));
  });

  test("creating a milestone puts it thirty days from today and selects it", () async {
    final bloc = await load();
    final inspector = OcptProductionInspectorBloc(modeBloc: bloc);
    addTearDown(inspector.close);

    inspector.add(const OcptProductionMilestoneCreationRequestedEvent(name: "New milestone"));
    final state = await stateWhere(bloc, (state) => state.selection != null);

    final milestone = (await harness.readPlan()).milestones.single;
    expect(state.selection, OcptProductionMilestoneSelection(milestone.id));
    expect(state.selectedMilestone!.name, "New milestone");
    expect(milestone.date, DateTime(2026, 5, 12));
  });

  test("the app resumed reads today again, and waits for the midnight after anew", () async {
    final lifeCycle = _LifeCycle();
    final bloc = await load(lifeCycle: lifeCycle);

    // The device slept past midnights the timer did not count, and wakes just before the next.
    clock = DateTime(2026, 4, 15, 23, 59, 59, 900);
    lifeCycle.emit(AppLifecycleState.resumed);
    await stateWhere(bloc, (state) => state.today == DateTime(2026, 4, 15));

    clock = DateTime(2026, 4, 16, 0, 0, 1);
    final state = await stateWhere(bloc, (state) => state.today == DateTime(2026, 4, 16));
    expect(state.today, DateTime(2026, 4, 16));
  });

  test("a task and a milestone are created from the day it really is", () async {
    final bloc = await load();
    final inspector = OcptProductionInspectorBloc(modeBloc: bloc);
    addTearDown(inspector.close);

    // Nothing told the mode that the day changed.
    clock = DateTime(2026, 4, 20, 9);
    inspector.add(const OcptProductionTaskCreationRequestedEvent(title: "New task"));
    final created = await stateWhere(bloc, (state) => state.selection != null);
    expect(created.today, DateTime(2026, 4, 20));
    expect((await harness.readPlan()).tasks.single.startDate, DateTime(2026, 4, 20));

    clock = DateTime(2026, 4, 21, 9);
    inspector.add(const OcptProductionMilestoneCreationRequestedEvent(name: "New milestone"));
    await stateWhere(bloc, (state) => state.selectedMilestone != null);
    expect((await harness.readPlan()).milestones.single.date, DateTime(2026, 5, 21));
  });
}
