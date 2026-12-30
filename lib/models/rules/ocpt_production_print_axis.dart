// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';

/// A month label of the printed timeline: the month it names, where it starts and what it says.
typedef OcptProductionMonthLabel = ({DateTime month, double x, String text});

/// The narrowest space, in points, left between a month label and the next one.
const double _labelGap = 4;

/// The space, in points, between the start of a month and its label.
const double ocptProductionMonthLabelInset = 2;

/// The numbers of months that may separate two labels.
const List<int> _monthSteps = [1, 2, 3, 6, 12, 24, 60, 120, 600];

/// Get the axis printing [plan] over [width]: from the first day of the month of its earliest date
/// to the last day of the month of its latest one. Null when the plan holds no date.
OcptProductionScale? ocptProductionPrintAxis({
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

  return OcptProductionScale(
    firstDay: firstDay,
    lastDay: lastDay,
    dayWidth: width / (ocptDaysBetween(firstDay, lastDay) + 1),
  );
}

/// Get the month labels of [scale] printed over [width], a character being [charWidth] wide: one
/// every so many months, the fewest that leaves every label clear of the next, a year replacing the
/// month from a step of twelve on.
///
/// The first month is labelled even off the step, unless the next label would squeeze it. A label
/// that would pass the right edge is left out.
List<OcptProductionMonthLabel> ocptProductionMonthLabels({
  required OcptProductionScale scale,
  required String Function(DateTime month) monthLabel,
  required double charWidth,
  required double width,
}) {
  final months = <DateTime>[
    for (
      var month = scale.firstDay;
      !month.isAfter(scale.lastDay);
      month = DateTime(month.year, month.month + 1)
    )
      month,
  ];
  double widthOf(OcptProductionMonthLabel label) => label.text.length * charWidth;
  bool isClear(OcptProductionMonthLabel before, OcptProductionMonthLabel after) =>
      after.x - before.x >= widthOf(before) + _labelGap;
  OcptProductionMonthLabel labelOf(DateTime month, int step) =>
      (month: month, x: scale.xOf(month), text: step >= 12 ? "${month.year}" : monthLabel(month));
  List<OcptProductionMonthLabel> labelsOn(int step) => [
    for (final month in months)
      if ((month.year * 12 + month.month - 1) % step == 0) labelOf(month, step),
  ];
  bool isReadable(List<OcptProductionMonthLabel> labels) => [
    for (var index = 1; index < labels.length; index++) isClear(labels[index - 1], labels[index]),
  ].every((isLabelClear) => isLabelClear);

  final step = _monthSteps.firstWhere(
    (step) => isReadable(labelsOn(step)),
    orElse: () => _monthSteps.last,
  );
  final found = [
    for (final label in labelsOn(step))
      if (label.x + ocptProductionMonthLabelInset + widthOf(label) <= width) label,
  ];
  final first = labelOf(months.first, step);
  if (found.firstOrNull?.month != first.month && (found.isEmpty || isClear(first, found.first))) {
    found.insert(0, first);
  }

  return found;
}

/// Get [text] cut to [maxLength] characters, ending on an ellipsis when something was left out.
String ocptProductionCutToFit(String text, int maxLength) {
  final runes = text.runes.toList();
  if (runes.length <= maxLength) {
    return text;
  }

  return maxLength <= 0 ? "" : "${String.fromCharCodes(runes.take(maxLength - 1))}…";
}
