// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';

/// What the schedule selects to bring an object a conflict is about into view.
class OcptScheduleObjectTarget extends Equatable {
  /// The id of the shooting day to select.
  final String dayId;

  /// The id of the block to select on that day, or null to select the day alone.
  final String? blockId;

  /// Whether the object is one the day view shows (a slot, an event, what a slot holds), so that
  /// the day view is to be opened rather than the agenda.
  final bool isInDayView;

  /// Class constructor
  const OcptScheduleObjectTarget({required this.dayId, this.blockId, this.isInDayView = false});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [dayId, blockId, isInDayView];
}

/// Get what the schedule selects for the object [request] names, or null when neither it nor a day
/// that holds it is among [dayIds].
///
/// The nearest live object wins: a deleted slot brings up its day, a block its own selection on
/// its day. A block, a slot or an event belongs to the day whose step comes before it in the place.
OcptScheduleObjectTarget? ocptScheduleObjectTargetOf(
  OcptConflictGoToRequest request,
  Set<String> dayIds,
) {
  String? blockId;
  var isInDayView = false;
  for (final step in request.liveStepsInnermostFirst) {
    switch (step.tableName) {
      case 'shooting_day_blocks':
        blockId ??= step.rowId;
      case 'shooting_slots' || 'shooting_day_events':
        isInDayView = true;
      case 'shooting_days':
        if (dayIds.contains(step.rowId)) {
          return OcptScheduleObjectTarget(
            dayId: step.rowId,
            blockId: blockId,
            isInDayView: isInDayView,
          );
        }
    }
  }

  return null;
}
