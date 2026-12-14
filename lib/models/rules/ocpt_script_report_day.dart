// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sound_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_summary.dart';

/// One printed day: its header, its summary and, in shooting order, its shots.
class OcptScriptReportDay extends Equatable {
  /// The id of the shooting day.
  final String dayId;

  /// The number of the day, which its tag is made of.
  final int dayNumber;

  /// The calendar date of the day.
  final DateTime date;

  /// The summary of the day.
  final OcptScriptReportSummary summary;

  /// Whether the day holds a take of any kind.
  final bool hasTakes;

  /// The devices that have a line on a take of the day, cameras then recorders: the columns of
  /// every table of the day.
  final List<OcptRecordingDevice> columns;

  /// The shots with a take that day, by their first take of the day; empty when the shooting order
  /// is not printed.
  final List<OcptScriptReportShot> shots;

  /// The sound-only takes that go at the end of the day; empty when the shooting order is not
  /// printed.
  final List<OcptScriptReportSoundTake> closingTakes;

  /// Class constructor
  const OcptScriptReportDay({
    required this.dayId,
    required this.dayNumber,
    required this.date,
    required this.summary,
    required this.hasTakes,
    required this.columns,
    required this.shots,
    required this.closingTakes,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportDay(dayNumber: $dayNumber, shots: ${shots.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    dayId,
    dayNumber,
    date,
    summary,
    hasTakes,
    columns,
    shots,
    closingTakes,
  ];
}
