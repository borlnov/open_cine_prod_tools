// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_selection_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_mode_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_package_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_versions_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';

/// The tables whose rows the plan reads: a deleted person is left out of the assignees, so theirs
/// are among them.
const Set<String> _ocptProductionPlanTables = {'milestones', 'tasks', 'task_assignees', 'people'};

/// The tables whose rows the people of the mode are read from.
const Set<String> _ocptProductionPeopleTables = {
  'people',
  'person_positions',
  'person_skills',
  'person_unavailabilities',
};

/// The data read for the parts of the mode that were asked for, null for the others.
typedef _OcptProductionRead = ({
  OcptProductionPlan? plan,
  List<OcptPerson>? people,
  List<OcptShootingDay>? shootingDays,
});

/// The bloc class of the production mode: its **mode bloc**.
///
/// It owns the plan (milestones and tasks), the people and the shooting days read with it, the day
/// it is, the shared selection and the chrome (central view, width of a day, person filter, right
/// dock).
/// Writes belong to the view blocs, which write through the services, have the plan read again
/// ([reload]) and then move the selection.
///
/// **Today** comes from a clock the bloc is given, is read again with every read and before a
/// creation, and a timer armed for the next midnight reads it again while the mode stays open. That
/// timer does not count the time the device sleeps, so the app resumed reads today and arms it
/// again. The timer goes with the bloc.
class OcptProductionBloc extends BlocForMixin<OcptProductionState>
    with
        MixinAsyncInitBloc<OcptProductionState>,
        MixinOcptProjectVersionsBloc<OcptProductionState>,
        MixinOcptProjectPackageBloc<OcptProductionState>,
        MixinOcptModeBloc<OcptProductionState, OcptProductionReloadScope> {
  /// The delay between the last keystroke in a sheet and its write.
  static const defaultFieldEditDebounce = Duration(seconds: 2);

  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The manager used to load and persist the chrome of the mode.
  final OcptPropertiesManager _propertiesManager;

  /// The router manager used to navigate back to the home page when leaving the workspace.
  final OcptRouterManager _routerManager;

  /// The manager the project package export goes through.
  final OcptExportManager _exportManager;

  /// Asks what time it is.
  final DateTime Function() _now;

  /// The timer armed for the next midnight, or null before the first read.
  Timer? _midnightTimer;

  /// The subscription to the app's life cycle, or null when there is no manager of it.
  StreamSubscription<AppLifecycleState?>? _lifeCycleSubscription;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsBloc.projectsManager}
  @protected
  @override
  OcptProjectsManager get projectsManager => _projectsManager;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageBloc.exportManager}
  @protected
  @override
  OcptExportManager get exportManager => _exportManager;

  /// {@macro open_cine_prod_tools.modeBlocConstructor}
  OcptProductionBloc({
    OcptProjectsManager? projectsManager,
    OcptPropertiesManager? propertiesManager,
    OcptRouterManager? routerManager,
    OcptExportManager? exportManager,
    AppLifeCycleManager? appLifeCycleManager,
    DateTime Function()? now,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
       _routerManager = routerManager ?? globalGetIt().get<OcptRouterManager>(),
       _exportManager = exportManager ?? globalGetIt().get<OcptExportManager>(),
       _now = now ?? DateTime.now,
       super(OcptProductionState.init(today: ocptDayOf((now ?? DateTime.now)()))) {
    _lifeCycleSubscription = (appLifeCycleManager ?? _registeredLifeCycleManager())?.lifeCycleStream
        .listen(_onLifeCycleChanged);
  }

  /// Get the calendar day it is now, having the mode told when it is another than the one shown.
  DateTime readToday() {
    final today = ocptDayOf(_now());
    if (today != state.today) {
      addUnlessClosing(const OcptProductionDayChangedEvent());
    }

    return today;
  }

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptProductionBackRequestedEvent>(_onBackRequested);
    on<OcptProductionRightDockTabSelectedEvent>(_onRightDockTabSelected);
    on<OcptProductionRightDockToggledEvent>(_onRightDockToggled);
    on<OcptProductionRightDockClosedEvent>(_onRightDockClosed);
    on<OcptProductionRightDockFractionChangedEvent>(_onRightDockFractionChanged);
    on<OcptProductionViewSelectedEvent>(_onViewSelected);
    on<OcptProductionDayWidthSelectedEvent>(_onDayWidthSelected);
    on<OcptProductionFilterSelectedEvent>(_onFilterSelected);
    on<OcptProductionTodayRequestedEvent>(_onTodayRequested);
    on<OcptProductionDayChangedEvent>(_onDayChanged);
    on<OcptProductionTaskSelectedEvent>(_onTaskSelected);
    on<OcptProductionMilestoneSelectedEvent>(_onMilestoneSelected);
    on<OcptProductionObjectRevealedEvent>(_onObjectRevealed);
    onAwaited<OcptProductionSelectionCreatedEvent>(_onSelectionCreated);
    on<OcptProductionWriteFailedEvent>(_onWriteFailed);
    on<OcptProductionWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Have every view write what it holds, then clear the selection, which means nothing once a
  /// preview swaps the database. False when a typed edit could not be written.
  @protected
  @override
  Future<bool> flushPendingProjectWrites(Emitter<OcptProductionState> emitter) async {
    if (!await _flushAllPendingWrites()) {
      return false;
    }

    emitter(_stateWithSelectionCleared());
    return true;
  }

  /// {@macro open_cine_prod_tools.MixinOcptModeBloc.flushAllPendingWritesIn}
  @protected
  @override
  Future<bool> flushAllPendingWritesIn(Emitter<OcptProductionState> emitter) =>
      _flushAllPendingWrites();

  /// {@macro open_cine_prod_tools.MixinOcptModeBloc.reloadScopesForAppliedChanges}
  ///
  /// In this mode: the parts read from one of the tables the changes touched.
  @protected
  @override
  Set<OcptProductionReloadScope> reloadScopesForAppliedChanges(OcptAppliedChanges changes) => {
    if (changes.tableNames.any(_ocptProductionPlanTables.contains)) OcptProductionReloadScope.plan,
    if (changes.tableNames.any(_ocptProductionPeopleTables.contains))
      OcptProductionReloadScope.people,
    if (changes.tableNames.contains('shooting_days')) OcptProductionReloadScope.shootingDays,
  };

  /// {@macro open_cine_prod_tools.MixinOcptModeBloc.reloadScopesIn}
  ///
  /// The selection and the person filter are reconciled with what was read, in the very state that
  /// carries it.
  @protected
  @override
  Future<bool> reloadScopesIn(
    Set<OcptProductionReloadScope> scopes,
    Emitter<OcptProductionState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return false;
    }

    final read = await _read(project, scopes);
    if (read != null) {
      emitter(_stateWithRead(read));
      if (state.rightDockTab == OcptProductionRightDockTab.versions) {
        add(const OcptProjectWorkingCopyRefreshRequestedEvent());
      }
    }

    return read != null;
  }

  /// Write what the views hold without touching the state, for a view leaving the tree.
  Future<void> flushPendingFieldEdits() => runPendingWritesFlushersWithoutState();

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsBloc.reloadFromProjectDatabase}
  @protected
  @override
  Future<bool> reloadFromProjectDatabase(Emitter<OcptProductionState> emitter) => _load(emitter);

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptProductionState> emit}) async {
    await super.initAsyncBloc(emit: emit);
    final _ = await _load(emit);
  }

  /// Read today again when the app is resumed: a device that slept left the midnight timer behind.
  /// A desktop resumes its window each time it takes the focus back, which costs one read of the
  /// clock.
  void _onLifeCycleChanged(AppLifecycleState? lifeCycleState) {
    if (lifeCycleState == AppLifecycleState.resumed) {
      addUnlessClosing(const OcptProductionDayChangedEvent());
    }
  }

  /// Ask every view to write what it holds, and answer whether they all could.
  @useResult
  Future<bool> _flushAllPendingWrites() async {
    final run = await runPendingWritesFlushers();
    return !run.hasFailed;
  }

  /// Read the parts of [project] that [scopes] names, or null when one could not be read.
  Future<_OcptProductionRead?> _read(
    OcptOpenProjectModel project,
    Set<OcptProductionReloadScope> scopes,
  ) async {
    OcptProductionPlan? plan;
    List<OcptPerson>? people;
    List<OcptShootingDay>? shootingDays;
    var isRead = true;

    // A switch over an enum names every value: a new scope does not compile until it is read here.
    for (final scope in scopes) {
      switch (scope) {
        case OcptProductionReloadScope.plan:
          final read = await _projectsManager.productionService.loadPlan(
            database: project.database,
          );
          plan = read.value;
          isRead = !read.isError;
        case OcptProductionReloadScope.people:
          final read = await _projectsManager.peopleService.loadPeople(
            database: project.database,
            projectFilePath: project.path,
          );
          people = read.value;
          isRead = !read.isError;
        case OcptProductionReloadScope.shootingDays:
          final read = await _projectsManager.scheduleService.loadSchedule(
            database: project.database,
          );
          shootingDays = read.value?.days;
          isRead = !read.isError;
      }

      if (!isRead) {
        break;
      }
    }

    return isRead ? (plan: plan, people: people, shootingDays: shootingDays) : null;
  }

  /// Get the state carrying what [read] holds: today read again, a selection naming a row that is
  /// gone dropped, and a filter on a person who takes no task any more lifted.
  OcptProductionState _stateWithRead(_OcptProductionRead read) {
    final plan = read.plan ?? state.plan;
    final selection = state.selection;
    final isSelectionGone = switch (selection) {
      null => false,
      OcptProductionTaskSelection() => !plan.tasks.any((task) => task.id == selection.id),
      OcptProductionMilestoneSelection() => !plan.milestones.any(
        (milestone) => milestone.id == selection.id,
      ),
    };
    final filter = state.filter;
    final isFilterStale = filter is OcptProductionAssigneeFilter && !plan.tasks.any(filter.matches);

    return state.copyWithDataRead(
      plan: read.plan,
      people: read.people,
      shootingDays: read.shootingDays,
      today: ocptDayOf(_now()),
      isFilterStale: isFilterStale,
      isSelectionGone: isSelectionGone,
    );
  }

  /// Get the state with nothing selected.
  OcptProductionState _stateWithSelectionCleared() =>
      state.selection == null ? state : state.copyWithSelectionCleared();

  /// Load the whole mode: the persisted chrome, then the project's data.
  ///
  /// This is also the version hook, so it emits which version is previewed with what it read.
  /// Answers false when the project could not be read, in which case nothing is emitted.
  @useResult
  Future<bool> _load(Emitter<OcptProductionState> emitter) async {
    final rightDockFraction = await _propertiesManager.productionRightDockFraction.loadOr(
      OcptWorkspaceDock.rightDefaultFraction,
    );
    final lastRightDockTab = await _propertiesManager.productionLastRightDockTab.loadOr(
      OcptProductionRightDockTab.inspector,
    );
    final view = await _propertiesManager.productionLastView.loadOr(OcptProductionView.timeline);
    final dayWidth = ocptProductionClampedDayWidth(
      await _propertiesManager.productionDayWidth.loadOr(ocptProductionWeeksDayWidth),
    );

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(
        state.copyWithChromeLoaded(
          rightDockFraction: rightDockFraction,
          lastRightDockTab: lastRightDockTab,
          view: view,
          dayWidth: dayWidth,
        ),
      );
      return true;
    }

    // Queued with the views' reloads: a read made here but emitted after a newer one would put
    // older data over it.
    return runSerially(() async {
      final previewedVersion = project.previewedVersion;
      final read = await _read(project, OcptProductionReloadScope.values.toSet());
      if (read == null) {
        return false;
      }

      emitter(
        _stateWithRead(read).copyWithProjectLoaded(
          title: project.name,
          previewedVersionId: previewedVersion?.id,
          rightDockFraction: rightDockFraction,
          lastRightDockTab: lastRightDockTab,
          view: view,
          dayWidth: dayWidth,
        ),
      );
      _armMidnightTimer();
      return true;
    });
  }

  /// Arm the timer for the next midnight of the clock, unless the bloc is closing.
  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    if (isClosing) {
      return;
    }

    final now = _now();
    final midnight = ocptAddDays(now, 1);
    _midnightTimer = Timer(midnight.difference(now), () {
      addUnlessClosing(const OcptProductionDayChangedEvent());
    });
  }

  /// Raise the write error a view reported.
  void _onWriteFailed(OcptProductionWriteFailedEvent event, Emitter<OcptProductionState> emitter) =>
      emitter(state.copyWithWriteError());

  /// Forget the write error, once the person was told.
  void _onWriteErrorDismissed(
    OcptProductionWriteErrorDismissedEvent event,
    Emitter<OcptProductionState> emitter,
  ) => emitter(state.copyWithWriteErrorDismissed());

  /// Read today again, and arm the timer for the midnight after.
  void _onDayChanged(OcptProductionDayChangedEvent event, Emitter<OcptProductionState> emitter) {
    emitter(state.copyWithDayChanged(today: ocptDayOf(_now())));
    _armMidnightTimer();
  }

  /// Leave the workspace: write what is pending, close the current project, and navigate back.
  Future<void> _onBackRequested(
    OcptProductionBackRequestedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    await runPendingWritesFlushers();
    final closed = await _projectsManager.closeCurrentProject();
    if (closed.isError) {
      return;
    }

    _routerManager.pop();
  }

  /// Select a tab of the right dock, once what is pending is written.
  Future<void> _onRightDockTabSelected(
    OcptProductionRightDockTabSelectedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    if (!await _flushAllPendingWrites()) {
      return;
    }

    final isAlreadyActive = state.rightDockTab == event.tab;
    await _persistLastRightDockTab(event.tab);
    emitter(state.copyWithRightDockTab(tab: event.tab));

    if (!isAlreadyActive && event.tab == OcptProductionRightDockTab.versions) {
      add(const OcptProjectWorkingCopyRefreshRequestedEvent());
    }
  }

  /// Toggle the right dock: an open one closes, a closed one reopens on its last tab.
  Future<void> _onRightDockToggled(
    OcptProductionRightDockToggledEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    if (state.rightDockTab != null) {
      emitter(state.copyWithRightDockClosed());
      return;
    }

    emitter(state.copyWithRightDockReopened());
    if (state.lastRightDockTab == OcptProductionRightDockTab.versions) {
      add(const OcptProjectWorkingCopyRefreshRequestedEvent());
    }
  }

  /// Close the right dock.
  void _onRightDockClosed(
    OcptProductionRightDockClosedEvent event,
    Emitter<OcptProductionState> emitter,
  ) => emitter(state.copyWithRightDockClosed());

  /// Apply and persist the right dock's new width fraction.
  Future<void> _onRightDockFractionChanged(
    OcptProductionRightDockFractionChangedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    await _propertiesManager.productionRightDockFraction.store(event.fraction);
    emitter(state.copyWithRightDockFraction(fraction: event.fraction));
  }

  /// Persist [tab] as the mode's last right dock tab, unless it already is.
  Future<void> _persistLastRightDockTab(OcptProductionRightDockTab tab) async {
    if (state.lastRightDockTab == tab) {
      return;
    }

    await _propertiesManager.productionLastRightDockTab.store(tab);
  }

  /// Show another central view, once what is pending is written, and remember it.
  Future<void> _onViewSelected(
    OcptProductionViewSelectedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    if (!await _flushAllPendingWrites()) {
      return;
    }

    await _propertiesManager.productionLastView.store(event.view);
    emitter(state.copyWithView(view: event.view));
  }

  /// Zoom the timeline, and remember it.
  Future<void> _onDayWidthSelected(
    OcptProductionDayWidthSelectedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    final dayWidth = ocptProductionClampedDayWidth(event.dayWidth);
    await _propertiesManager.productionDayWidth.store(dayWidth);
    emitter(state.copyWithDayWidth(dayWidth: dayWidth));
  }

  /// Show the tasks of another person.
  void _onFilterSelected(
    OcptProductionFilterSelectedEvent event,
    Emitter<OcptProductionState> emitter,
  ) => emitter(state.copyWithFilter(filter: event.filter));

  /// Count one more request to bring the timeline back to today, reading today again.
  void _onTodayRequested(
    OcptProductionTodayRequestedEvent event,
    Emitter<OcptProductionState> emitter,
  ) => emitter(state.copyWithTodayRequested(today: ocptDayOf(_now())));

  /// Select a task, once what is pending is written. An id naming no task is ignored.
  Future<void> _onTaskSelected(
    OcptProductionTaskSelectedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    if (!await _flushAllPendingWrites()) {
      return;
    }

    if (state.plan.tasks.any((task) => task.id == event.taskId)) {
      await _inspect(
        OcptProductionTaskSelection(event.taskId),
        OcptProductionSelectionCause.selected,
        emitter,
      );
    }
  }

  /// Select a milestone, once what is pending is written. An id naming no milestone is ignored.
  Future<void> _onMilestoneSelected(
    OcptProductionMilestoneSelectedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    if (!await _flushAllPendingWrites()) {
      return;
    }

    if (state.plan.milestones.any((milestone) => milestone.id == event.milestoneId)) {
      await _inspect(
        OcptProductionMilestoneSelection(event.milestoneId),
        OcptProductionSelectionCause.selected,
        emitter,
      );
    }
  }

  /// Bring into view what a conflict or an alert is about, once what is pending is written. A
  /// milestone only shows on the timeline. A row the plan does not hold is ignored.
  Future<void> _onObjectRevealed(
    OcptProductionObjectRevealedEvent event,
    Emitter<OcptProductionState> emitter,
  ) async {
    if (!await _flushAllPendingWrites()) {
      return;
    }

    final selection = event.selection;
    final isHeld = switch (selection) {
      OcptProductionTaskSelection() => state.plan.tasks.any((task) => task.id == selection.id),
      OcptProductionMilestoneSelection() => state.plan.milestones.any(
        (milestone) => milestone.id == selection.id,
      ),
    };
    if (!isHeld) {
      return;
    }

    if (selection is OcptProductionMilestoneSelection &&
        state.view != OcptProductionView.timeline) {
      await _propertiesManager.productionLastView.store(OcptProductionView.timeline);
      emitter(state.copyWithView(view: OcptProductionView.timeline));
    }

    await _inspect(selection, OcptProductionSelectionCause.revealed, emitter);
  }

  /// Select what a view created, without writing what is pending: the view did so.
  Future<void> _onSelectionCreated(
    OcptProductionSelectionCreatedEvent event,
    Emitter<OcptProductionState> emitter,
  ) => _inspect(event.selection, OcptProductionSelectionCause.created, emitter);

  /// Select [selection] because of [cause] and open the dock on its sheet. A filter that would hide
  /// the task is lifted.
  Future<void> _inspect(
    OcptProductionSelection selection,
    OcptProductionSelectionCause cause,
    Emitter<OcptProductionState> emitter,
  ) async {
    await _persistLastRightDockTab(OcptProductionRightDockTab.inspector);

    final isHidden =
        selection is OcptProductionTaskSelection &&
        state.plan.tasks.any((task) => task.id == selection.id && !state.filter.matches(task));
    emitter(
      state.copyWithInspected(selection: selection, cause: cause, isHiddenByFilter: isHidden),
    );
  }

  /// Get the registered [AppLifeCycleManager], or null when there is none, as in a test that
  /// registers none.
  static AppLifeCycleManager? _registeredLifeCycleManager() =>
      AbsGlobalManager.instance != null && globalGetIt().isRegistered<AppLifeCycleManager>()
      ? globalGetIt().get<AppLifeCycleManager>()
      : null;

  /// Stop following the app's life cycle and cancel the midnight timer, then close the bloc.
  @override
  Future<void> close() async {
    _midnightTimer?.cancel();
    await _lifeCycleSubscription?.cancel();
    return super.close();
  }
}
