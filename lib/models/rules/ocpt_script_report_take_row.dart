// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_cell.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// One take, as one row of a shot's table of takes.
class OcptScriptReportTakeRow extends Equatable {
  /// The number of the take.
  final int takeNumber;

  /// The number of the shooting day the take was made on, for the `Day` column.
  final int dayNumber;

  /// When the take was recorded, in local time.
  final DateTime recordedAt;

  /// How long the take ran in milliseconds, or null while it was not timed.
  final int? durationMs;

  /// The verdict of the script supervisor.
  final OcptTakeVerdict verdict;

  /// Whether the take is circled.
  final bool isCircled;

  /// Whether the take was shot without sound.
  final bool isMos;

  /// Whether `no sound` has to be said in the notes, because the table has no recorder column to
  /// say it in.
  final bool isNoSoundInNotes;

  /// What each device of the table recorded, one entry per column, null where the device has no
  /// line on the take.
  final List<OcptScriptReportDeviceCell?> cells;

  /// The words of the tags put on the take.
  final List<String> tags;

  /// How many photos name the take.
  final int photoCount;

  /// Class constructor
  const OcptScriptReportTakeRow({
    required this.takeNumber,
    required this.dayNumber,
    required this.recordedAt,
    required this.durationMs,
    required this.verdict,
    required this.isCircled,
    required this.isMos,
    required this.isNoSoundInNotes,
    required this.cells,
    required this.tags,
    required this.photoCount,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportTakeRow(takeNumber: $takeNumber, day: $dayNumber)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    takeNumber,
    dayNumber,
    recordedAt,
    durationMs,
    verdict,
    isCircled,
    isMos,
    isNoSoundInNotes,
    cells,
    tags,
    photoCount,
  ];
}
