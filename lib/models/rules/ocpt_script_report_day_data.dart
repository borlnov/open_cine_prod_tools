// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_context.dart';

/// What one printed day holds, read once for the summary, the shooting order and the script order.
///
/// A working class of the building, built once and dropped with it.
class OcptScriptReportDayData {
  /// The shooting day.
  final OcptShootingDay day;

  /// The takes made this day on each shot, by the shot's id, in take number order: picture takes
  /// and takes of a planned sound-only shot.
  final Map<String, List<OcptTake>> takesByShotId;

  /// The sound-only takes improvised this day, in the order they were made.
  final List<OcptTake> improvised;

  /// The shots the schedule placed on the day, once each, in running order.
  final List<OcptShot> placedShots;

  /// The placed shots, then every other shot that has a take this day.
  final List<OcptShot> dayShots;

  /// Every take of the day, picture and sound, in the order they were made.
  final List<OcptTake> allTakes;

  /// Class constructor
  OcptScriptReportDayData._({
    required this.day,
    required this.takesByShotId,
    required this.improvised,
    required this.placedShots,
    required this.dayShots,
    required this.allTakes,
  });

  /// Build the data of [day] from [context].
  factory OcptScriptReportDayData.of(OcptScriptReportContext context, OcptShootingDay day) {
    final byShot = <String, List<OcptTake>>{};
    for (final entry in context.source.takesByShotId.entries) {
      if (context.shotOf(entry.key) == null) {
        continue;
      }
      final takes = [
        for (final take in entry.value)
          if (take.shootingDayId == day.id) take,
      ];
      if (takes.isNotEmpty) {
        byShot[entry.key] = takes;
      }
    }

    final improvised = [
      for (final take in context.source.soundOnlyTakes)
        if (take.shootingDayId == day.id) take,
    ]..sort(ocptScriptReportTakeOrder);

    final placed = <OcptShot>[];
    final seen = <String>{};
    for (final line in ocptOnSetLinesOfDay(context.source.plan, day.id)) {
      if (line is OcptOnSetShotLine && seen.add(line.shot.id)) {
        placed.add(line.shot);
      }
    }

    final others = [
      for (final shotId in byShot.keys)
        if (!seen.contains(shotId)) context.shotOf(shotId)!,
    ]..sort((a, b) => ocptScriptReportTakeOrder(byShot[a.id]!.first, byShot[b.id]!.first));

    return OcptScriptReportDayData._(
      day: day,
      takesByShotId: byShot,
      improvised: improvised,
      placedShots: placed,
      dayShots: [...placed, ...others],
      allTakes: [for (final takes in byShot.values) ...takes, ...improvised]
        ..sort(ocptScriptReportTakeOrder),
    );
  }

  /// Get the takes made this day on [shotId], in take number order.
  List<OcptTake> takesOf(String shotId) => takesByShotId[shotId] ?? const [];
}

/// Compare two takes in the order they were made: by the moment they were recorded, then by their
/// number.
int ocptScriptReportTakeOrder(OcptTake a, OcptTake b) {
  final byTime = a.recordedAt.compareTo(b.recordedAt);

  return byTime != 0 ? byTime : a.takeNumber.compareTo(b.takeNumber);
}
