// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_production_timeline_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_drag_handle.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/events/production_base_event.dart';

/// The events of the production mode's timeline.
sealed class OcptProductionTimelineEvent extends OcptProductionEvent {
  /// Class constructor
  const OcptProductionTimelineEvent();
}

/// Fold or unfold the tasks of a milestone, or of the group of the tasks that have none.
class OcptProductionFoldToggledEvent extends OcptProductionTimelineEvent {
  /// The id of the milestone, or null for the group of the tasks that have none.
  final String? milestoneId;

  /// Class constructor
  const OcptProductionFoldToggledEvent({required this.milestoneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, milestoneId];
}

/// Take hold of a bar, or of a milestone.
class OcptProductionDragStartedEvent extends OcptProductionTimelineEvent {
  /// The id of the task or of the milestone.
  final String rowId;

  /// Whether [rowId] names a milestone.
  final bool isMilestone;

  /// The part held.
  final OcptProductionDragHandle handle;

  /// Class constructor
  const OcptProductionDragStartedEvent({
    required this.rowId,
    required this.isMilestone,
    required this.handle,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rowId, isMilestone, handle];
}

/// Move what is held to `days` days from where it was taken.
class OcptProductionDragMovedEvent extends OcptProductionTimelineEvent {
  /// The id of the task or of the milestone moved, ignored unless it is the one held.
  final String rowId;

  /// The number of days from the start of the gesture.
  final int days;

  /// Class constructor
  const OcptProductionDragMovedEvent({required this.rowId, required this.days});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rowId, days];
}

/// Let go of what is held, writing where it was dropped.
class OcptProductionDragDroppedEvent extends OcptProductionTimelineEvent {
  /// The id of the task or of the milestone let go of, ignored unless it is the one held.
  final String rowId;

  /// Class constructor
  const OcptProductionDragDroppedEvent({required this.rowId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rowId];
}

/// Give up the gesture in progress, writing nothing.
class OcptProductionDragCancelledEvent extends OcptProductionTimelineEvent {
  /// The id of the task or of the milestone given up, ignored unless it is the one held.
  final String rowId;

  /// Class constructor
  const OcptProductionDragCancelledEvent({required this.rowId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rowId];
}

/// Move a bar, or a milestone, by the keyboard: written at once.
class OcptProductionNudgedEvent extends OcptProductionTimelineEvent {
  /// The id of the task or of the milestone.
  final String rowId;

  /// Whether [rowId] names a milestone.
  final bool isMilestone;

  /// The part moved.
  final OcptProductionDragHandle handle;

  /// The number of days, negative towards the past.
  final int days;

  /// Class constructor
  const OcptProductionNudgedEvent({
    required this.rowId,
    required this.isMilestone,
    required this.handle,
    required this.days,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, rowId, isMilestone, handle, days];
}

/// Keep where the timeline was left, to come back to it, and what it was asked to show already.
class OcptProductionPlaceLeftEvent extends OcptProductionTimelineEvent {
  /// Where the view was.
  final OcptProductionTimelinePlace place;

  /// The last move of the selection the view answered.
  final int answeredSelectionEpoch;

  /// Class constructor
  const OcptProductionPlaceLeftEvent({required this.place, required this.answeredSelectionEpoch});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, place, answeredSelectionEpoch];
}
