// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_production_text_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/events/production_base_event.dart';

/// The events of `OcptProductionInspectorBloc`.
sealed class OcptProductionInspectorEvent extends OcptProductionEvent {
  /// Class constructor
  const OcptProductionInspectorEvent();
}

/// Create a task and open its sheet.
class OcptProductionTaskCreationRequestedEvent extends OcptProductionInspectorEvent {
  /// The title the task starts with, resolved by the mode.
  final String title;

  /// The milestone the task goes under, or null for none.
  final String? milestoneId;

  /// Class constructor
  const OcptProductionTaskCreationRequestedEvent({required this.title, this.milestoneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, title, milestoneId];
}

/// Create a milestone and open its sheet.
class OcptProductionMilestoneCreationRequestedEvent extends OcptProductionInspectorEvent {
  /// The name the milestone starts with, resolved by the mode.
  final String name;

  /// Class constructor
  const OcptProductionMilestoneCreationRequestedEvent({required this.name});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, name];
}

/// Record what was just typed into a field of a sheet.
class OcptProductionTextChangedEvent extends OcptProductionInspectorEvent {
  /// The id of the task or the milestone.
  final String rowId;

  /// The field typed into.
  final OcptProductionTextField field;

  /// The text of the field.
  final String rawValue;

  /// Class constructor
  const OcptProductionTextChangedEvent({
    required this.rowId,
    required this.field,
    required this.rawValue,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rowId, field, rawValue];
}

/// Write what was typed, once the pause after it is over.
class OcptProductionTextFlushRequestedEvent extends OcptProductionInspectorEvent {
  /// Class constructor
  const OcptProductionTextFlushRequestedEvent();
}

/// Tell that the name of what was just created has taken the focus.
class OcptProductionNameFocusedEvent extends OcptProductionInspectorEvent {
  /// The selection the focus was asked for.
  final int selectionEpoch;

  /// Class constructor
  const OcptProductionNameFocusedEvent({required this.selectionEpoch});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, selectionEpoch];
}

/// Set where a task stands.
class OcptProductionTaskStatusChangedEvent extends OcptProductionInspectorEvent {
  /// The id of the task.
  final String taskId;

  /// The status picked.
  final OcptTaskStatus status;

  /// Class constructor
  const OcptProductionTaskStatusChangedEvent({required this.taskId, required this.status});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, status];
}

/// Set the day a task starts.
class OcptProductionTaskStartChangedEvent extends OcptProductionInspectorEvent {
  /// The id of the task.
  final String taskId;

  /// The day picked.
  final DateTime startDate;

  /// Class constructor
  const OcptProductionTaskStartChangedEvent({required this.taskId, required this.startDate});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, startDate];
}

/// Set the day a task has to be finished by.
class OcptProductionTaskDeadlineChangedEvent extends OcptProductionInspectorEvent {
  /// The id of the task.
  final String taskId;

  /// The day picked.
  final DateTime deadline;

  /// Class constructor
  const OcptProductionTaskDeadlineChangedEvent({required this.taskId, required this.deadline});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, deadline];
}

/// Put a task under a milestone, or under none.
class OcptProductionTaskMilestoneChangedEvent extends OcptProductionInspectorEvent {
  /// The id of the task.
  final String taskId;

  /// The id of the milestone, or null for none.
  final String? milestoneId;

  /// Class constructor
  const OcptProductionTaskMilestoneChangedEvent({required this.taskId, required this.milestoneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, milestoneId];
}

/// Set the day a milestone falls on.
class OcptProductionMilestoneDateChangedEvent extends OcptProductionInspectorEvent {
  /// The id of the milestone.
  final String milestoneId;

  /// The day picked.
  final DateTime date;

  /// Class constructor
  const OcptProductionMilestoneDateChangedEvent({required this.milestoneId, required this.date});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, milestoneId, date];
}

/// Put a person on a task.
class OcptProductionPersonAssignedEvent extends OcptProductionInspectorEvent {
  /// The id of the task.
  final String taskId;

  /// The id of the person.
  final String personId;

  /// Class constructor
  const OcptProductionPersonAssignedEvent({required this.taskId, required this.personId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, personId];
}

/// Take a person off a task.
class OcptProductionPersonUnassignedEvent extends OcptProductionInspectorEvent {
  /// The id of the task.
  final String taskId;

  /// The id of the person.
  final String personId;

  /// Class constructor
  const OcptProductionPersonUnassignedEvent({required this.taskId, required this.personId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, personId];
}

/// Delete a task, once the person confirmed it.
class OcptProductionTaskDeletionConfirmedEvent extends OcptProductionInspectorEvent {
  /// The id of the task.
  final String taskId;

  /// Class constructor
  const OcptProductionTaskDeletionConfirmedEvent({required this.taskId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId];
}

/// Delete a milestone, once the person confirmed it.
class OcptProductionMilestoneDeletionConfirmedEvent extends OcptProductionInspectorEvent {
  /// The id of the milestone.
  final String milestoneId;

  /// Class constructor
  const OcptProductionMilestoneDeletionConfirmedEvent({required this.milestoneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, milestoneId];
}
