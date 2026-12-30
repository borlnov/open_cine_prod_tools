// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_print_axis.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';

/// The width, in points, of one Courier character of a month label.
const double _charWidth = 4.2;

/// The width, in points, left to the days on a landscape page of each format.
const Map<String, double> _chartWidths = {"A4": 441.89, "Letter": 392};

/// Get the axis of a plan running over [months] months from the first of [first].
OcptProductionScale _axisOf(DateTime first, int months, double width) => ocptProductionPrintAxis(
  plan: OcptProductionPlan(
    milestones: [
      OcptMilestone(id: "a", name: "A", date: first, description: ""),
      OcptMilestone(
        id: "b",
        name: "B",
        date: DateTime(first.year, first.month + months - 1, 15),
        description: "",
      ),
    ],
    tasks: const [],
  ),
  width: width,
)!;

/// Get the number of months from [from] to [to].
int _monthsBetween(DateTime from, DateTime to) =>
    (to.year - from.year) * 12 + to.month - from.month;

/// Run the tests of the month labels of the printed timeline.
void main() {
  setUpAll(initializeDateFormatting);

  for (final MapEntry(key: format, value: width) in _chartWidths.entries) {
    for (final locale in const ["fr", "en_GB"]) {
      test("month labels are evenly stepped and never overlap, $locale on $format", () {
        final label = DateFormat.yMMM(locale).format;
        for (var firstMonth = 1; firstMonth <= 12; firstMonth++) {
          for (var months = 1; months <= 60; months++) {
            final found = ocptProductionMonthLabels(
              scale: _axisOf(DateTime(2026, firstMonth), months, width),
              monthLabel: label,
              charWidth: _charWidth,
              width: width,
            );
            final reason =
                "$months months from month $firstMonth: "
                "${found.map((entry) => entry.text).join(" | ")}";

            expect(found, isNotEmpty, reason: reason);
            for (var index = 1; index < found.length; index++) {
              final previous = found[index - 1];
              expect(
                found[index].x - previous.x,
                greaterThanOrEqualTo(previous.text.length * _charWidth + 4),
                reason: reason,
              );
            }
            expect(
              found.last.x + 2 + found.last.text.length * _charWidth,
              lessThanOrEqualTo(width),
              reason: reason,
            );
            // Only the first label may stand off the step, when the plan starts between two.
            final steps = [
              for (var index = 1; index < found.length; index++)
                _monthsBetween(found[index - 1].month, found[index].month),
            ];
            if (steps.length > 1) {
              expect(steps.skip(1).toSet(), hasLength(1), reason: reason);
              expect(steps.first, lessThanOrEqualTo(steps.last), reason: reason);
            }
          }
        }
      });
    }
  }

  test("January to October in French on A4 labels every other month from January", () {
    final found = ocptProductionMonthLabels(
      scale: _axisOf(DateTime(2026), 10, _chartWidths["A4"]!),
      monthLabel: DateFormat.yMMM("fr").format,
      charWidth: _charWidth,
      width: _chartWidths["A4"]!,
    );

    expect([for (final entry in found) entry.month.month], [1, 3, 5, 7, 9]);
  });
}
