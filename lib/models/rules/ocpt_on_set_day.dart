// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_schedule_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_slot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';

/// One line of a shooting day, in the order the schedule runs it: either a shot or something that
/// is not one (a meal, a move, a rehearsal).
sealed class OcptOnSetLine {
  /// The id of the schedule block this line stands for.
  final String blockId;

  /// The minute of the day the block starts at, or null when the timeline could not place it.
  final int? startMinute;

  /// Class constructor
  const OcptOnSetLine({required this.blockId, required this.startMinute});
}

/// A line of the day that is a shot, an image shot or a planned sound-only take.
class OcptOnSetShotLine extends OcptOnSetLine {
  /// The shot the block places.
  final OcptShot shot;

  /// Class constructor
  const OcptOnSetShotLine({required super.blockId, required super.startMinute, required this.shot});
}

/// A line of the day that is not a shot: a block the crew only needs to know the hour of.
class OcptOnSetOtherLine extends OcptOnSetLine {
  /// The nature of the block.
  final OcptShootingBlockKind kind;

  /// The label the schedule gave the block, empty when it gave none.
  final String label;

  /// Class constructor
  const OcptOnSetOtherLine({
    required super.blockId,
    required super.startMinute,
    required this.kind,
    required this.label,
  });
}

/// Get the shooting day the mode opens on among [days]: the one dated today, failing that the next
/// one to come, failing that the last one shot — null only for a project holding no day.
///
/// [days] may come in any order: dates are compared, not positions. [now] is the moment the
/// choice is made for.
OcptShootingDay? ocptOnSetDefaultDay(List<OcptShootingDay> days, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  OcptShootingDay? nextToCome;
  OcptShootingDay? lastPast;

  DateTime dateOf(OcptShootingDay day) => DateTime(day.date.year, day.date.month, day.date.day);

  for (final day in days) {
    final date = dateOf(day);
    if (date == today) {
      return day;
    }

    if (date.isAfter(today)) {
      if (nextToCome == null || date.isBefore(dateOf(nextToCome))) {
        nextToCome = day;
      }
    } else if (lastPast == null || date.isAfter(dateOf(lastPast))) {
      lastPast = day;
    }
  }

  return nextToCome ?? lastPast;
}

/// Get the lines of day [dayId], in the order the schedule runs them: by the hour the timeline
/// puts each block at, ties and unplaced blocks keeping the order of the schedule itself.
///
/// A block that places a shot which no longer exists is left out: there is nothing to follow.
List<OcptOnSetLine> ocptOnSetLinesOfDay(OcptSchedulePlanSnapshot plan, String dayId) {
  final blocks = plan.schedule.blocksByDayId[dayId] ?? const <OcptShootingDayBlock>[];
  final entries = plan.timelinesOfDay(dayId)?.entries ?? const [];
  final startByBlockId = {for (final entry in entries) entry.blockId: entry.startMinute};

  final lines = <OcptOnSetLine>[];
  for (final block in blocks) {
    final start = startByBlockId[block.id];
    if (block.kind == OcptShootingBlockKind.shot) {
      final shot = block.shotId == null ? null : plan.shotsById[block.shotId];
      if (shot != null) {
        lines.add(OcptOnSetShotLine(blockId: block.id, startMinute: start, shot: shot));
      }
    } else {
      lines.add(
        OcptOnSetOtherLine(
          blockId: block.id,
          startMinute: start,
          kind: block.kind,
          label: block.label,
        ),
      );
    }
  }

  final indexed = [for (var index = 0; index < lines.length; index++) (index, lines[index])];
  indexed.sort((a, b) {
    final startA = a.$2.startMinute;
    final startB = b.$2.startMinute;
    if (startA != null && startB != null && startA != startB) {
      return startA.compareTo(startB);
    }

    return a.$1.compareTo(b.$1);
  });

  return [for (final (_, line) in indexed) line];
}

/// Get the shot that follows [shotId] in [lines], or null when it is the last one of the day or is
/// not among them.
OcptShot? ocptOnSetShotAfter(List<OcptOnSetLine> lines, String shotId) {
  final shots = [
    for (final line in lines)
      if (line is OcptOnSetShotLine) line.shot,
  ];
  final index = shots.indexWhere((shot) => shot.id == shotId);

  return index < 0 || index + 1 >= shots.length ? null : shots[index + 1];
}

/// Get the slot of day [dayId] the shot [shotId] is placed in, or null when no block of the day
/// places it in a slot.
OcptShootingSlot? ocptOnSetSlotOfShot(OcptSchedulePlanSnapshot plan, String dayId, String shotId) {
  final blocks = plan.schedule.blocksByDayId[dayId] ?? const <OcptShootingDayBlock>[];
  final slots = plan.schedule.slotsByDayId[dayId] ?? const <OcptShootingSlot>[];
  for (final block in blocks) {
    if (block.shotId != shotId) {
      continue;
    }
    for (final slot in slots) {
      if (slot.id == block.slotId) {
        return slot;
      }
    }
  }

  return null;
}
