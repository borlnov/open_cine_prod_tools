// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_script_order.dart';

/// The script supervisor's report: what the printed days hold, in shooting order, in script order
/// or in both, ready to be drawn.
class OcptScriptReport extends Equatable {
  /// The printed days, in day order, each with its header and its summary.
  final List<OcptScriptReportDay> days;

  /// Whether the days are printed in full, shot by shot, in shooting order.
  final bool isShootingOrder;

  /// The script-order part, or null when it is not printed.
  final OcptScriptReportScriptOrder? scriptOrder;

  /// Tell whether the report prints no day at all.
  bool get isEmpty => days.isEmpty;

  /// Tell whether the shooting-order part carries a heading: only when both orders are printed.
  bool get hasShootingHeading => isShootingOrder && scriptOrder != null;

  /// Tell whether the script-order part carries a heading: with a single order and a single day
  /// there is nothing to tell the part apart from.
  bool get hasScriptHeading => scriptOrder != null && (isShootingOrder || days.length > 1);

  /// Class constructor
  const OcptScriptReport({required this.days, required this.isShootingOrder, this.scriptOrder});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReport(days: ${days.length}, shootingOrder: $isShootingOrder)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [days, isShootingOrder, scriptOrder];
}
