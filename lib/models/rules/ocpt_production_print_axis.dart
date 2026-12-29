// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';

/// The axis of the printed timeline: whole months spread over the width of the page, and how many
/// months separate two labelled ones.
typedef OcptProductionPrintAxis = ({OcptProductionScale scale, int monthStep});

/// The narrowest distance two month labels are printed at.
const double _minLabelWidth = 40;

/// The numbers of months that may separate two labels.
const List<int> _monthSteps = [1, 2, 3, 6, 12, 24, 60, 120, 600];

/// Get the axis printing [plan] over [width]: from the first day of the month of its earliest date
/// to the last day of the month of its latest one. Null when the plan holds no date.
OcptProductionPrintAxis? ocptProductionPrintAxis({
  required OcptProductionPlan plan,
  required double width,
}) {
  final dates = [
    for (final milestone in plan.milestones) milestone.date,
    for (final task in plan.tasks) ...[
      ocptTaskShownDates(task).start,
      ocptTaskShownDates(task).deadline,
    ],
  ]..sort();
  if (dates.isEmpty) {
    return null;
  }

  final firstDay = DateTime(dates.first.year, dates.first.month);
  final lastDay = DateTime(dates.last.year, dates.last.month + 1, 0);
  final dayWidth = width / (ocptDaysBetween(firstDay, lastDay) + 1);
  final monthStep = _monthSteps.firstWhere(
    (step) => step * 30 * dayWidth >= _minLabelWidth,
    orElse: () => _monthSteps.last,
  );

  return (
    scale: OcptProductionScale(firstDay: firstDay, lastDay: lastDay, dayWidth: dayWidth),
    monthStep: monthStep,
  );
}

/// Get [text] cut to [maxLength] characters, ending on an ellipsis when something was left out.
String ocptProductionCutToFit(String text, int maxLength) {
  final runes = text.runes.toList();
  if (runes.length <= maxLength) {
    return text;
  }

  return maxLength <= 0 ? "" : "${String.fromCharCodes(runes.take(maxLength - 1))}…";
}
