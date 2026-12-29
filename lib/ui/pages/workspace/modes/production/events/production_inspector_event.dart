// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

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
