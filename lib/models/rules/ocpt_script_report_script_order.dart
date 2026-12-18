// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sound_take.dart';

/// The script-order part: the whole film in a row, every printed day together.
class OcptScriptReportScriptOrder extends Equatable {
  /// The devices that have a line on a take of the printed days, cameras then recorders.
  final List<OcptRecordingDevice> columns;

  /// Whether the tables of takes start with a `Day` column, which they do when more than one day
  /// is printed.
  final bool hasDayColumn;

  /// The sequences that have a printed shot, in the order of the script.
  final List<OcptScriptReportSequence> sequences;

  /// The sound-only takes that go at the very end: empty when the shooting order is printed too,
  /// which lists them once at the end of each day.
  final List<OcptScriptReportSoundTake> closingTakes;

  /// Class constructor
  const OcptScriptReportScriptOrder({
    required this.columns,
    required this.hasDayColumn,
    required this.sequences,
    required this.closingTakes,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportScriptOrder(sequences: ${sequences.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [columns, hasDayColumn, sequences, closingTakes];
}
