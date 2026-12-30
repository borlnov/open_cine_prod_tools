// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/events/production_base_event.dart';

/// The events of the production mode about its selection.
sealed class OcptProductionSelectionEvent extends OcptProductionEvent {
  /// Class constructor
  const OcptProductionSelectionEvent();
}

/// Select a task and open its sheet.
class OcptProductionTaskSelectedEvent extends OcptProductionSelectionEvent {
  /// The id of the task.
  final String taskId;

  /// Class constructor
  const OcptProductionTaskSelectedEvent({required this.taskId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId];
}

/// Select a milestone and open its sheet.
class OcptProductionMilestoneSelectedEvent extends OcptProductionSelectionEvent {
  /// The id of the milestone.
  final String milestoneId;

  /// Class constructor
  const OcptProductionMilestoneSelectedEvent({required this.milestoneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, milestoneId];
}

/// Select the task or the milestone a view has just created, lifting a filter that would hide it.
///
/// Dispatched by a view bloc once the plan read again holds the row.
class OcptProductionSelectionCreatedEvent extends OcptProductionSelectionEvent {
  /// What was created.
  final OcptProductionSelection selection;

  /// Class constructor
  const OcptProductionSelectionCreatedEvent({required this.selection});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, selection];
}

/// Select the task or the milestone an object of a conflict or of an alert stands for, lifting a
/// filter that would hide it and showing the view that holds it.
class OcptProductionObjectRevealedEvent extends OcptProductionSelectionEvent {
  /// What to bring into view.
  final OcptProductionSelection selection;

  /// Class constructor
  const OcptProductionObjectRevealedEvent({required this.selection});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, selection];
}
