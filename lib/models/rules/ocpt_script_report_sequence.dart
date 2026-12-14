// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_shot.dart';

/// A sequence of the script-order part: its number and heading, then its printed shots.
class OcptScriptReportSequence extends Equatable {
  /// The number of the sequence, with its episode when the project has several.
  final String number;

  /// The heading of the sequence.
  final String heading;

  /// The shots of the sequence that have a take, in the order of the shot list.
  final List<OcptScriptReportShot> shots;

  /// Class constructor
  const OcptScriptReportSequence({
    required this.number,
    required this.heading,
    required this.shots,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportSequence(number: $number, shots: ${shots.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [number, heading, shots];
}
