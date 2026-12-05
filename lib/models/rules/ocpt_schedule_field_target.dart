// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_schedule_snapshot.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_field.dart';

/// The row and the column an [OcptScheduleField] writes, and the text the row holds there.
typedef OcptScheduleFieldTarget = ({String table, String column, String? stored});

/// Get where the edit of [field] on the row [targetId] lands in [snapshot]: the SQL table, the
/// Dart column, and the text the snapshot holds there (null when the row is no longer in it).
OcptScheduleFieldTarget ocptScheduleFieldTargetOf(
  OcptScheduleSnapshot? snapshot,
  OcptScheduleField field,
  String targetId,
) {
  final slots = snapshot?.slotsByDayId.values.expand((slots) => slots) ?? const [];
  final blocks = snapshot?.blocksByDayId.values.expand((blocks) => blocks) ?? const [];
  final events = snapshot?.eventsByDayId.values.expand((events) => events) ?? const [];
  final day = snapshot?.daysById[targetId];
  final slot = slots.where((slot) => slot.id == targetId).firstOrNull;
  final block = blocks.where((block) => block.id == targetId).firstOrNull;
  final event = events.where((event) => event.id == targetId).firstOrNull;
  final crew = slots
      .expand((slot) => slot.crew)
      .where((member) => member.id == targetId)
      .firstOrNull;
  final cast = slots
      .expand((slot) => slot.cast)
      .where((member) => member.id == targetId)
      .firstOrNull;
  final guest = slots
      .expand((slot) => slot.guests)
      .where((guest) => guest.id == targetId)
      .firstOrNull;

  return switch (field) {
    OcptScheduleField.dayCrewNote => (
      table: 'shooting_days',
      column: 'crewNote',
      stored: day?.crewNote,
    ),
    OcptScheduleField.dayWeatherNote => (
      table: 'shooting_days',
      column: 'weatherNote',
      stored: day?.weatherNote,
    ),
    OcptScheduleField.dayNotes => (table: 'shooting_days', column: 'notes', stored: day?.notes),
    OcptScheduleField.slotLabel => (table: 'shooting_slots', column: 'label', stored: slot?.label),
    OcptScheduleField.slotNotes => (table: 'shooting_slots', column: 'notes', stored: slot?.notes),
    OcptScheduleField.blockLabel => (
      table: 'shooting_day_blocks',
      column: 'label',
      stored: block?.label,
    ),
    OcptScheduleField.blockNotes => (
      table: 'shooting_day_blocks',
      column: 'notes',
      stored: block?.notes,
    ),
    OcptScheduleField.blockCrewNote => (
      table: 'shooting_day_blocks',
      column: 'crewNote',
      stored: block?.crewNote,
    ),
    OcptScheduleField.crewMemberCustomLabel => (
      table: 'shooting_slot_crew',
      column: 'customLabel',
      stored: crew?.customLabel,
    ),
    OcptScheduleField.crewMemberNotes => (
      table: 'shooting_slot_crew',
      column: 'notes',
      stored: crew?.notes,
    ),
    OcptScheduleField.castMemberNotes => (
      table: 'shooting_slot_cast',
      column: 'notes',
      stored: cast?.notes,
    ),
    OcptScheduleField.guestReason => (
      table: 'shooting_slot_guests',
      column: 'reason',
      stored: guest?.reason,
    ),
    OcptScheduleField.guestNotes => (
      table: 'shooting_slot_guests',
      column: 'notes',
      stored: guest?.notes,
    ),
    OcptScheduleField.dayEventLabel => (
      table: 'shooting_day_events',
      column: 'label',
      stored: event?.label,
    ),
    OcptScheduleField.dayEventNotes => (
      table: 'shooting_day_events',
      column: 'notes',
      stored: event?.notes,
    ),
  };
}
