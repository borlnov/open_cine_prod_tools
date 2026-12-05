// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:collection/collection.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';

/// The columns of a block a pick of the schedule writes.
enum OcptScheduleBlockBaseColumn {
  /// How long the block lasts.
  durationMinutes,

  /// The hour the block is pinned to.
  anchorMinute,

  /// The sequence of a hold block.
  sceneId,
}

/// Get the bases of the place of slot [slotId] as [snapshot] shows it, or none when it holds no
/// such slot: what a pick of a place is chosen over.
OcptEditBases ocptSlotPlaceBases(OcptScheduleSnapshot? snapshot, String slotId) {
  final slot = snapshot?.slotsByDayId.values
      .expand((slots) => slots)
      .firstWhereOrNull((slot) => slot.id == slotId);

  return {
    if (slot != null)
      ('shooting_slots', slotId): {'locationId': slot.locationId, 'setId': slot.setId},
  };
}

/// Get the bases of the anchor of slot [slotId] as [snapshot] shows it, or none when it holds no
/// such slot.
OcptEditBases ocptSlotAnchorBases(OcptScheduleSnapshot? snapshot, String slotId) {
  final slot = snapshot?.slotsByDayId.values
      .expand((slots) => slots)
      .firstWhereOrNull((slot) => slot.id == slotId);

  return {
    if (slot != null)
      ('shooting_slots', slotId): {
        'anchorEdge': slot.anchorEdge,
        'anchorMinute': slot.anchorMinute,
        'anchorSlotId': slot.anchorSlotId,
      },
  };
}

/// Get the bases of the position of crew assignment [crewMemberId] as [snapshot] shows it, or
/// none when it holds none.
OcptEditBases ocptCrewMemberBases(OcptScheduleSnapshot? snapshot, String crewMemberId) {
  final member = snapshot?.slotsByDayId.values
      .expand((slots) => slots)
      .expand((slot) => slot.crew)
      .firstWhereOrNull((member) => member.id == crewMemberId);

  return {
    if (member != null)
      ('shooting_slot_crew', crewMemberId): {
        'positionId': member.positionId,
        'customLabel': member.customLabel,
      },
  };
}

/// Get the bases of the hour of day event [eventId] as [snapshot] shows it, or none when it holds
/// no such event.
OcptEditBases ocptDayEventBases(OcptScheduleSnapshot? snapshot, String eventId) {
  final event = snapshot?.eventsByDayId.values
      .expand((events) => events)
      .firstWhereOrNull((event) => event.id == eventId);

  return {
    if (event != null) ('shooting_day_events', eventId): {'minute': event.minute},
  };
}

/// Get the base of [column] of block [blockId] as [snapshot] shows it, or none when it holds no
/// such block.
OcptEditBases ocptBlockBases(
  OcptScheduleSnapshot? snapshot,
  String blockId,
  OcptScheduleBlockBaseColumn column,
) {
  final block = snapshot?.blocksByDayId.values
      .expand((blocks) => blocks)
      .firstWhereOrNull((block) => block.id == blockId);

  return {
    if (block != null)
      ('shooting_day_blocks', blockId): {
        column.name: switch (column) {
          OcptScheduleBlockBaseColumn.durationMinutes => block.durationMinutes,
          OcptScheduleBlockBaseColumn.anchorMinute => block.anchorMinute,
          OcptScheduleBlockBaseColumn.sceneId => block.sceneId,
        },
      },
  };
}

/// Get the bases of the date and the status of [day], or none when it is null: what a pick of
/// either is chosen over. A date is a number of milliseconds, as a saved row reports it.
OcptEditBases ocptDayBases(OcptShootingDay? day) => {
  if (day != null)
    ('shooting_days', day.id): {'date': day.date.millisecondsSinceEpoch, 'status': day.status},
};
