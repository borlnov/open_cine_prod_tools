// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_selection_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_text_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_milestone_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_task_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_empty_mode.dart';

/// The inspector of the production mode: the sheet of the task or the milestone selected, or an
/// invitation to select one.
class OcptProductionInspectorView extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// Called with the task whose deletion is asked for.
  final ValueChanged<OcptTask>? onTaskDeletionRequested;

  /// Called with the milestone whose deletion is asked for.
  final ValueChanged<OcptMilestone>? onMilestoneDeletionRequested;

  /// Class constructor
  const OcptProductionInspectorView({
    super.key,
    required this.state,
    required this.onTaskDeletionRequested,
    required this.onMilestoneDeletionRequested,
  });

  /// Build the inspector.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final task = state.selectedTask;
    final milestone = state.selectedMilestone;

    if (task == null && milestone == null) {
      return OcptWorkspaceEmptyMode(
        icon: Icons.checklist_outlined,
        message: tr.productionInspectorEmptyMessage,
      );
    }

    return SingleChildScrollView(
      // A sheet of its own per row, so that nothing of one is left in the next.
      key: ValueKey((task?.id, milestone?.id)),
      padding: const EdgeInsets.all(16),
      child: BlocBuilder<OcptProductionInspectorBloc, OcptProductionInspectorState>(
        builder: (context, inspector) => task != null
            ? _TaskSheetOf(
                state: state,
                inspector: inspector,
                task: task,
                onDeletionRequested: onTaskDeletionRequested,
              )
            : _MilestoneSheetOf(
                state: state,
                inspector: inspector,
                milestone: milestone!,
                onDeletionRequested: onMilestoneDeletionRequested,
              ),
      ),
    );
  }
}

/// The task sheet wired to the inspector bloc.
class _TaskSheetOf extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// The inspector's state.
  final OcptProductionInspectorState inspector;

  /// The task shown.
  final OcptTask task;

  /// Called with the task whose deletion is asked for.
  final ValueChanged<OcptTask>? onDeletionRequested;

  /// Class constructor
  const _TaskSheetOf({
    required this.state,
    required this.inspector,
    required this.task,
    required this.onDeletionRequested,
  });

  /// Build the sheet, every write withheld under a preview.
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OcptProductionInspectorBloc>();
    final isReadOnly = state.isPreviewingVersion;
    final onDeletionRequested = this.onDeletionRequested;
    final focusRequest = _focusRequestOf(state, inspector);

    void type(OcptProductionTextField field, String value) =>
        bloc.add(OcptProductionTextChangedEvent(rowId: task.id, field: field, rawValue: value));

    return OcptProductionTaskSheet(
      task: task,
      milestones: state.plan.milestones,
      people: state.people,
      today: state.today,
      title: inspector.textOf(task.id, OcptProductionTextField.taskTitle, task.title),
      description: inspector.textOf(
        task.id,
        OcptProductionTextField.taskDescription,
        task.description,
      ),
      titleFocusRequest: focusRequest,
      onTitleFocused: () =>
          bloc.add(OcptProductionNameFocusedEvent(selectionEpoch: state.selectionEpoch)),
      onTitleChanged: isReadOnly ? null : (value) => type(OcptProductionTextField.taskTitle, value),
      onDescriptionChanged: isReadOnly
          ? null
          : (value) => type(OcptProductionTextField.taskDescription, value),
      onStatusChanged: isReadOnly
          ? null
          : (OcptTaskStatus status) =>
                bloc.add(OcptProductionTaskStatusChangedEvent(taskId: task.id, status: status)),
      onStartChanged: isReadOnly
          ? null
          : (date) =>
                bloc.add(OcptProductionTaskStartChangedEvent(taskId: task.id, startDate: date)),
      onDeadlineChanged: isReadOnly
          ? null
          : (date) =>
                bloc.add(OcptProductionTaskDeadlineChangedEvent(taskId: task.id, deadline: date)),
      onMilestoneChanged: isReadOnly
          ? null
          : (milestoneId) => bloc.add(
              OcptProductionTaskMilestoneChangedEvent(taskId: task.id, milestoneId: milestoneId),
            ),
      onPersonAssigned: isReadOnly
          ? null
          : (personId) =>
                bloc.add(OcptProductionPersonAssignedEvent(taskId: task.id, personId: personId)),
      onPersonUnassigned: isReadOnly
          ? null
          : (personId) =>
                bloc.add(OcptProductionPersonUnassignedEvent(taskId: task.id, personId: personId)),
      onDeletionRequested: isReadOnly || onDeletionRequested == null
          ? null
          : () => onDeletionRequested(task),
    );
  }
}

/// The milestone sheet wired to the inspector bloc.
class _MilestoneSheetOf extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// The inspector's state.
  final OcptProductionInspectorState inspector;

  /// The milestone shown.
  final OcptMilestone milestone;

  /// Called with the milestone whose deletion is asked for.
  final ValueChanged<OcptMilestone>? onDeletionRequested;

  /// Class constructor
  const _MilestoneSheetOf({
    required this.state,
    required this.inspector,
    required this.milestone,
    required this.onDeletionRequested,
  });

  /// Build the sheet, every write withheld under a preview.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final bloc = context.read<OcptProductionInspectorBloc>();
    final isReadOnly = state.isPreviewingVersion;
    final onDeletionRequested = this.onDeletionRequested;
    final tasks = state.plan.tasks.where((task) => task.milestoneId == milestone.id).toList();

    void type(OcptProductionTextField field, String value) => bloc.add(
      OcptProductionTextChangedEvent(rowId: milestone.id, field: field, rawValue: value),
    );

    return OcptProductionMilestoneSheet(
      milestone: milestone,
      taskCount: tasks.length,
      doneCount: tasks.where((task) => task.status == OcptTaskStatus.done).length,
      today: state.today,
      name: inspector.textOf(milestone.id, OcptProductionTextField.milestoneName, milestone.name),
      description: inspector.textOf(
        milestone.id,
        OcptProductionTextField.milestoneDescription,
        milestone.description,
      ),
      nameFocusRequest: _focusRequestOf(state, inspector),
      onNameFocused: () =>
          bloc.add(OcptProductionNameFocusedEvent(selectionEpoch: state.selectionEpoch)),
      onNameChanged: isReadOnly
          ? null
          : (value) => type(OcptProductionTextField.milestoneName, value),
      onDescriptionChanged: isReadOnly
          ? null
          : (value) => type(OcptProductionTextField.milestoneDescription, value),
      onDateChanged: isReadOnly
          ? null
          : (date) => bloc.add(
              OcptProductionMilestoneDateChangedEvent(milestoneId: milestone.id, date: date),
            ),
      onTaskCreationRequested: isReadOnly
          ? null
          : () => bloc.add(
              OcptProductionTaskCreationRequestedEvent(
                title: tr.productionDefaultTaskName,
                milestoneId: milestone.id,
              ),
            ),
      onDeletionRequested: isReadOnly || onDeletionRequested == null
          ? null
          : () => onDeletionRequested(milestone),
    );
  }
}

/// Get what asks the name field for the focus: the selection of a creation whose field has not
/// taken it yet, or null.
Object? _focusRequestOf(OcptProductionState state, OcptProductionInspectorState inspector) =>
    state.selectionCause == OcptProductionSelectionCause.created &&
        inspector.focusedSelectionEpoch != state.selectionEpoch
    ? state.selectionEpoch
    : null;
