// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_text_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';

/// The number of days between today and the day a new milestone falls on.
const int _ocptNewMilestoneDelayDays = 30;

/// The bloc of the production mode's sheets: the writes made from them, and the texts typed into
/// them and not written yet.
///
/// It creates the tasks and the milestones, then has the mode read the plan again and select what
/// was created. Dates, status, milestone, people and deletions are written at once; the texts are
/// written [OcptProductionBloc.defaultFieldEditDebounce] after the last keystroke, or when the
/// mode asks.
///
/// **Failing.** A write that fails raises the mode's write error
/// (`OcptProductionWriteFailedEvent`). A flush that fails answers `failed` and keeps the typed
/// texts, which the next flush writes again.
class OcptProductionInspectorBloc
    extends AbsOcptViewBloc<OcptProductionInspectorState, OcptProductionState, OcptProductionBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The delay between the last keystroke and its write.
  final Duration _fieldEditDebounce;

  /// {@macro open_cine_prod_tools.viewBlocConstructorWithDebounce}
  OcptProductionInspectorBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    this._fieldEditDebounce = OcptProductionBloc.defaultFieldEditDebounce,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       super(const OcptProductionInspectorState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptProductionTaskCreationRequestedEvent>(_onTaskCreationRequested);
    on<OcptProductionMilestoneCreationRequestedEvent>(_onMilestoneCreationRequested);
    on<OcptProductionTextChangedEvent>(_onTextChanged);
    on<OcptProductionTextFlushRequestedEvent>(_onTextFlushRequested);
    on<OcptProductionNameFocusedEvent>(_onNameFocused);
    on<OcptProductionTaskStatusChangedEvent>(_onTaskStatusChanged);
    on<OcptProductionTaskStartChangedEvent>(_onTaskStartChanged);
    on<OcptProductionTaskDeadlineChangedEvent>(_onTaskDeadlineChanged);
    on<OcptProductionTaskMilestoneChangedEvent>(_onTaskMilestoneChanged);
    on<OcptProductionMilestoneDateChangedEvent>(_onMilestoneDateChanged);
    on<OcptProductionPersonAssignedEvent>(_onPersonAssigned);
    on<OcptProductionPersonUnassignedEvent>(_onPersonUnassigned);
    on<OcptProductionTaskDeletionConfirmedEvent>(_onTaskDeletionConfirmed);
    on<OcptProductionMilestoneDeletionConfirmedEvent>(_onMilestoneDeletionConfirmed);
  }

  /// Drop the typed texts whose row the plan read again no longer holds.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptProductionState> event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    if (!event.hasReloaded) {
      return;
    }

    final plan = modeBloc.state.plan;
    final rowIds = {
      for (final task in plan.tasks) task.id,
      for (final milestone in plan.milestones) milestone.id,
    };
    final kept = Map.of(state.pendingFieldEdits)..removeWhere((key, _) => !rowIds.contains(key.$1));
    if (kept.length != state.pendingFieldEdits.length) {
      emitter(state.copyWithFieldEditsKept(pendingFieldEdits: kept));
    }
  }

  /// Write the typed texts, have the mode read the plan again, and only then forget what was
  /// written, so that a field never falls back to the value it had before.
  @override
  Future<OcptPendingWritesStatus> onFlushRequested(
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    cancelDebounce();

    final pending = state.pendingFieldEdits;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyWithFieldEditsDropped());
      return OcptPendingWritesStatus.ok;
    }

    final written = await _writeTexts(project.database, pending);
    if (written.isError) {
      addToMode(const OcptProductionWriteFailedEvent());
      return OcptPendingWritesStatus.failed;
    }

    if (!await modeBloc.reload({OcptProductionReloadScope.plan})) {
      return OcptPendingWritesStatus.failed;
    }

    emitter(
      state.copyWithFieldEditsWritten(
        pendingFieldEdits: ocptPendingEditsAfterWrite(
          current: state.pendingFieldEdits,
          written: pending,
        ),
      ),
    );
    _refreshWorkingCopy();

    return OcptPendingWritesStatus.ok;
  }

  /// Write the typed texts without touching the state, for a view leaving the tree.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();

    final project = _projectsManager.currentProject;
    if (state.pendingFieldEdits.isEmpty || project == null) {
      return;
    }

    final _ = await flushEditsWithoutState(
      state.pendingFieldEdits,
      (edits) => _writeTexts(project.database, edits),
    );
  }

  /// Write [edits], one field at a time, and answer the first failure, or `ok`.
  @useResult
  Future<OcptDatabaseOutcome> _writeTexts(
    OcptProjectDatabase database,
    Map<(String, OcptProductionTextField), String> edits,
  ) => writeEachEdit(edits, (key, value) async {
    final (rowId, field) = key;
    final service = _projectsManager.productionService;

    return switch (field) {
      OcptProductionTextField.taskTitle => await service.updateTask(
        database: database,
        taskId: rowId,
        title: Value(value),
      ),
      OcptProductionTextField.taskDescription => await service.updateTask(
        database: database,
        taskId: rowId,
        description: Value(value),
      ),
      OcptProductionTextField.milestoneName => await service.updateMilestone(
        database: database,
        milestoneId: rowId,
        name: Value(value),
      ),
      OcptProductionTextField.milestoneDescription => await service.updateMilestone(
        database: database,
        milestoneId: rowId,
        description: Value(value),
      ),
    };
  });

  /// Record `event.rawValue` as typed and not written, and (re)start the pause before its write.
  Future<void> _onTextChanged(
    OcptProductionTextChangedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    final key = (event.rowId, event.field);
    rememberEditBase(
      key,
      table: event.field.table,
      rowId: event.rowId,
      column: event.field.column,
      stored: () => _storedText(event.rowId, event.field),
    );
    emitter(state.copyWithFieldEditTyped(key: key, value: event.rawValue));
    restartDebounce(_fieldEditDebounce, const OcptProductionTextFlushRequestedEvent());
  }

  /// Get the text the plan holds in [field] of the row [rowId], or null when the row is gone.
  String? _storedText(String rowId, OcptProductionTextField field) {
    final plan = modeBloc.state.plan;
    final task = plan.tasks.where((task) => task.id == rowId).firstOrNull;
    final milestone = plan.milestones.where((milestone) => milestone.id == rowId).firstOrNull;

    return switch (field) {
      OcptProductionTextField.taskTitle => task?.title,
      OcptProductionTextField.taskDescription => task?.description,
      OcptProductionTextField.milestoneName => milestone?.name,
      OcptProductionTextField.milestoneDescription => milestone?.description,
    };
  }

  /// Write the typed texts once the pause after them is over.
  Future<void> _onTextFlushRequested(
    OcptProductionTextFlushRequestedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    await onFlushRequested(emitter);
  }

  /// Remember that the name of the creation `event.selectionEpoch` selected took the focus, so
  /// that it takes it once.
  Future<void> _onNameFocused(
    OcptProductionNameFocusedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async => emitter(state.copyWithNameFocused(selectionEpoch: event.selectionEpoch));

  /// Create a task titled `event.title`, running from today, then select it.
  Future<void> _onTaskCreationRequested(
    OcptProductionTaskCreationRequestedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    if (!await _flushBeforeCreating()) {
      return;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final milestone = modeBloc.state.plan.milestones
        .where((milestone) => milestone.id == event.milestoneId)
        .firstOrNull;
    final dates = ocptNewTaskDates(today: modeBloc.state.today, milestone: milestone);
    final created = await _projectsManager.productionService.createTask(
      database: project.database,
      title: event.title,
      startDate: dates.start,
      deadline: dates.deadline,
      milestoneId: milestone?.id,
    );
    if (created.isError) {
      addToMode(const OcptProductionWriteFailedEvent());
      return;
    }

    // Null when the write was refused, under a preview.
    final taskId = created.value;
    if (taskId != null) {
      await _selectCreated(OcptProductionTaskSelection(taskId));
    }
  }

  /// Create a milestone named `event.name`, a month from today, then select it.
  Future<void> _onMilestoneCreationRequested(
    OcptProductionMilestoneCreationRequestedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    if (!await _flushBeforeCreating()) {
      return;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final created = await _projectsManager.productionService.createMilestone(
      database: project.database,
      name: event.name,
      date: ocptAddDays(modeBloc.state.today, _ocptNewMilestoneDelayDays),
    );
    if (created.isError) {
      addToMode(const OcptProductionWriteFailedEvent());
      return;
    }

    final milestoneId = created.value;
    if (milestoneId != null) {
      await _selectCreated(OcptProductionMilestoneSelection(milestoneId));
    }
  }

  /// Write what is pending before a creation moves the selection. A creation that cannot go on is
  /// told, since nothing else would show that the request was heard.
  Future<bool> _flushBeforeCreating() async {
    final isFlushed = await modeBloc.flushAllPendingWrites();
    if (!isFlushed) {
      addToMode(const OcptProductionWriteFailedEvent());
    }

    return isFlushed;
  }

  /// Have the plan read again, then [selection] selected.
  Future<void> _selectCreated(OcptProductionSelection selection) async {
    if (!await modeBloc.reload({OcptProductionReloadScope.plan})) {
      return;
    }

    await addToModeAndWait(OcptProductionSelectionCreatedEvent(selection: selection));
    _refreshWorkingCopy();
  }

  /// Set the status of a task, written at once.
  Future<void> _onTaskStatusChanged(
    OcptProductionTaskStatusChangedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _write(
    editBases: _basesOfTask(event.taskId),
    action: (database) => _projectsManager.productionService.updateTask(
      database: database,
      taskId: event.taskId,
      status: Value(event.status),
    ),
  );

  /// Set the start of a task, the deadline following when the start passes it.
  Future<void> _onTaskStartChanged(
    OcptProductionTaskStartChangedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _writeDates(event.taskId, (dates) => ocptTaskDatesWithStart(dates, event.startDate));

  /// Set the deadline of a task, the start following when the deadline comes before it.
  Future<void> _onTaskDeadlineChanged(
    OcptProductionTaskDeadlineChangedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _writeDates(event.taskId, (dates) => ocptTaskDatesWithDeadline(dates, event.deadline));

  /// Write, in one go, the two dates [move] makes of those of the task [taskId].
  Future<void> _writeDates(String taskId, OcptTaskDates Function(OcptTaskDates dates) move) async {
    final task = _taskOf(taskId);
    if (task == null) {
      return;
    }

    final dates = move((start: task.startDate, deadline: task.deadline));
    await _write(
      editBases: _basesOfTask(taskId),
      action: (database) => _projectsManager.productionService.updateTask(
        database: database,
        taskId: taskId,
        startDate: Value(dates.start),
        deadline: Value(dates.deadline),
      ),
    );
  }

  /// Put a task under a milestone, or under none, written at once.
  Future<void> _onTaskMilestoneChanged(
    OcptProductionTaskMilestoneChangedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _write(
    editBases: _basesOfTask(event.taskId),
    action: (database) => _projectsManager.productionService.updateTask(
      database: database,
      taskId: event.taskId,
      milestoneId: Value(event.milestoneId),
    ),
  );

  /// Set the day of a milestone, written at once.
  Future<void> _onMilestoneDateChanged(
    OcptProductionMilestoneDateChangedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) {
    final milestone = modeBloc.state.plan.milestones
        .where((milestone) => milestone.id == event.milestoneId)
        .firstOrNull;

    return _write(
      editBases: {
        if (milestone != null)
          ('milestones', milestone.id): {'date': milestone.date.millisecondsSinceEpoch},
      },
      action: (database) => _projectsManager.productionService.updateMilestone(
        database: database,
        milestoneId: event.milestoneId,
        date: Value(event.date),
      ),
    );
  }

  /// Put a person on a task, written at once.
  Future<void> _onPersonAssigned(
    OcptProductionPersonAssignedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _write(
    action: (database) => _projectsManager.productionService.assignPerson(
      database: database,
      taskId: event.taskId,
      personId: event.personId,
    ),
  );

  /// Take a person off a task, written at once.
  Future<void> _onPersonUnassigned(
    OcptProductionPersonUnassignedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _write(
    action: (database) => _projectsManager.productionService.unassignPerson(
      database: database,
      taskId: event.taskId,
      personId: event.personId,
    ),
  );

  /// Delete a task and close its sheet.
  Future<void> _onTaskDeletionConfirmed(
    OcptProductionTaskDeletionConfirmedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _delete(
    event.taskId,
    (database) =>
        _projectsManager.productionService.deleteTask(database: database, taskId: event.taskId),
  );

  /// Delete a milestone and close its sheet.
  Future<void> _onMilestoneDeletionConfirmed(
    OcptProductionMilestoneDeletionConfirmedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) => _delete(
    event.milestoneId,
    (database) => _projectsManager.productionService.deleteMilestone(
      database: database,
      milestoneId: event.milestoneId,
    ),
  );

  /// Delete the row [rowId] through [action], then close the dock if it still is on the sheet.
  ///
  /// The texts typed into the row and not written go with it, dropped by the reload.
  Future<void> _delete(
    String rowId,
    Future<OcptDatabaseOutcome> Function(OcptProjectDatabase database) action,
  ) async {
    final wasShown = modeBloc.state.selection?.id == rowId;
    if (!await _write(action: action)) {
      return;
    }

    if (wasShown && modeBloc.state.rightDockTab == OcptProductionRightDockTab.inspector) {
      addToMode(const OcptProductionRightDockClosedEvent());
    }
  }

  /// Write a change of the plan through [action] at once, then have the mode read the plan again.
  /// Answers whether the write landed and was read: a failure raises the mode's write error.
  Future<bool> _write({
    required Future<OcptDatabaseOutcome> Function(OcptProjectDatabase database) action,
    OcptEditBases editBases = const {},
  }) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return false;
    }

    final written = await writeImmediately(
      () => ocptRunWithEditBases(editBases, () => action(project.database)),
    );
    if (written.isError) {
      addToMode(const OcptProductionWriteFailedEvent());
      return false;
    }

    final isRead = await modeBloc.reload({OcptProductionReloadScope.plan});
    _refreshWorkingCopy();

    return isRead;
  }

  /// Get the task [taskId] as the plan holds it, or null when it is gone.
  OcptTask? _taskOf(String taskId) =>
      modeBloc.state.plan.tasks.where((task) => task.id == taskId).firstOrNull;

  /// Get the bases of the values of task [taskId] a pick is chosen from.
  OcptEditBases _basesOfTask(String taskId) {
    final task = _taskOf(taskId);

    return {
      if (task != null)
        ('tasks', taskId): {
          'status': task.status,
          'startDate': task.startDate.millisecondsSinceEpoch,
          'deadline': task.deadline.millisecondsSinceEpoch,
          'milestoneId': task.milestoneId,
        },
    };
  }

  /// Ask for the working copy's card to be read again while the tab showing it is open.
  void _refreshWorkingCopy() {
    if (modeBloc.state.rightDockTab == OcptProductionRightDockTab.versions) {
      addToMode(const OcptProjectWorkingCopyRefreshRequestedEvent());
    }
  }
}
