// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/events/production_base_event.dart';

/// The events of the production mode's board.
sealed class OcptProductionBoardEvent extends OcptProductionEvent {
  /// Class constructor
  const OcptProductionBoardEvent();
}

/// Take hold of a card.
class OcptProductionCardTakenEvent extends OcptProductionBoardEvent {
  /// The id of the task.
  final String taskId;

  /// Class constructor
  const OcptProductionCardTakenEvent({required this.taskId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId];
}

/// Let go of the card held, over a column or outside them all.
class OcptProductionCardDroppedEvent extends OcptProductionBoardEvent {
  /// The id of the task let go of, ignored unless it is the one held.
  final String taskId;

  /// The status of the column under the card, or null outside them all.
  final OcptTaskStatus? status;

  /// Class constructor
  const OcptProductionCardDroppedEvent({required this.taskId, required this.status});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, status];
}

/// Give up the drag of a card, writing nothing.
class OcptProductionCardDragCancelledEvent extends OcptProductionBoardEvent {
  /// The id of the task given up, ignored unless it is the one held.
  final String taskId;

  /// Class constructor
  const OcptProductionCardDragCancelledEvent({required this.taskId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId];
}

/// Move a task to another status from the menu of its card.
class OcptProductionCardMoveRequestedEvent extends OcptProductionBoardEvent {
  /// The id of the task.
  final String taskId;

  /// The status picked.
  final OcptTaskStatus status;

  /// Class constructor
  const OcptProductionCardMoveRequestedEvent({required this.taskId, required this.status});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, taskId, status];
}
