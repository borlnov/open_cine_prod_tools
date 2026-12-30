// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// The state of `OcptProductionBoardBloc`: the card held, and the statuses written and not read
/// back yet.
class OcptProductionBoardState extends BlocStateForMixin<OcptProductionBoardState> {
  /// The id of the task whose card is held, or null.
  final String? draggedTaskId;

  /// The statuses written and not read back yet, by the id of their task.
  final Map<String, OcptTaskStatus> heldStatuses;

  /// The ids of [heldStatuses] whose write landed but could not be read back.
  final Set<String> unreadTaskIds;

  /// Class constructor
  const OcptProductionBoardState({
    required this.draggedTaskId,
    required this.heldStatuses,
    required this.unreadTaskIds,
  });

  /// Build the state of a bloc that holds nothing.
  const OcptProductionBoardState.init()
    : draggedTaskId = null,
      heldStatuses = const {},
      unreadTaskIds = const {};

  /// Get [plan] with every task standing where its card shows.
  OcptProductionPlan shownPlanOf(OcptProductionPlan plan) => heldStatuses.isEmpty
      ? plan
      : OcptProductionPlan(
          milestones: plan.milestones,
          tasks: [
            for (final task in plan.tasks)
              switch (heldStatuses[task.id]) {
                null => task,
                final status => task.copyWithStatus(status),
              },
          ],
        );

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  ///
  /// [draggedTaskId] goes back to null through [forceDraggedTaskIdValue].
  @override
  OcptProductionBoardState copyWith({
    String? draggedTaskId,
    bool forceDraggedTaskIdValue = false,
    Map<String, OcptTaskStatus>? heldStatuses,
    Set<String>? unreadTaskIds,
  }) => OcptProductionBoardState(
    draggedTaskId: draggedTaskId ?? (forceDraggedTaskIdValue ? null : this.draggedTaskId),
    heldStatuses: heldStatuses ?? this.heldStatuses,
    unreadTaskIds: unreadTaskIds ?? this.unreadTaskIds,
  );

  /// Copy this state holding the card of [taskId].
  OcptProductionBoardState copyWithCardTaken({required String taskId}) =>
      copyWith(draggedTaskId: taskId);

  /// Copy this state holding no card.
  OcptProductionBoardState copyWithoutDrag() => copyWith(forceDraggedTaskIdValue: true);

  /// Copy this state with [status] written for [taskId] and awaited, no card held.
  OcptProductionBoardState copyWithMoved({
    required String taskId,
    required OcptTaskStatus status,
  }) => copyWith(
    forceDraggedTaskIdValue: true,
    heldStatuses: {...heldStatuses, taskId: status},
    unreadTaskIds: {...unreadTaskIds}..remove(taskId),
  );

  /// Copy this state no longer holding the status of [taskId], which the plan shows or refused.
  OcptProductionBoardState copyWithReleased({required String taskId}) => copyWith(
    heldStatuses: {...heldStatuses}..remove(taskId),
    unreadTaskIds: {...unreadTaskIds}..remove(taskId),
  );

  /// Copy this state keeping the status of [taskId], written but not read back.
  OcptProductionBoardState copyWithUnread({required String taskId}) =>
      copyWith(unreadTaskIds: {...unreadTaskIds, taskId});

  /// Copy this state with what the plan read again leaves of it: the card [draggedTaskId] held,
  /// and [heldStatuses] as given.
  OcptProductionBoardState copyWithModeChange({
    required String? draggedTaskId,
    required Map<String, OcptTaskStatus> heldStatuses,
    required Set<String> unreadTaskIds,
  }) => copyWith(
    draggedTaskId: draggedTaskId,
    forceDraggedTaskIdValue: draggedTaskId == null,
    heldStatuses: heldStatuses,
    unreadTaskIds: unreadTaskIds,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, draggedTaskId, heldStatuses, unreadTaskIds];
}
