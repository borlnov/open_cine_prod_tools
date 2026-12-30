// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_timeline_marks.dart';

/// Run the tests of what the production timeline writes and draws at a width of a day.
void main() {
  test("a day wide enough holds its number", () {
    expect(ocptProductionTimelineMarksOf(dayWidth: 22).numbersDays, isTrue);
    expect(ocptProductionTimelineMarksOf(dayWidth: 19).numbersDays, isFalse);
    expect(ocptProductionTimelineMarksOf(dayWidth: 22, textScale: 2).numbersDays, isFalse);
  });

  test("weeks and months too close are skipped", () {
    final months = ocptProductionTimelineMarksOf(dayWidth: 7);
    expect((months.weekLabelStep, months.weekLineStep, months.monthStep), (1, 1, 1));
    final narrowest = ocptProductionTimelineMarksOf(dayWidth: ocptProductionMinDayWidth);
    expect((narrowest.weekLabelStep, narrowest.weekLineStep, narrowest.monthStep), (2, 2, 2));
    final scaled = ocptProductionTimelineMarksOf(dayWidth: 2.5, textScale: 2);
    expect((scaled.weekLabelStep, scaled.monthStep), (4, 3));
  });

  test("no label and no line comes closer than its room, at any width", () {
    for (var width = ocptProductionMinDayWidth; width <= ocptProductionMaxDayWidth; width += 0.5) {
      for (final scale in [1.0, 1.6, 2.0]) {
        final marks = ocptProductionTimelineMarksOf(dayWidth: width, textScale: scale);
        expect(marks.weekLabelStep * 7 * width, greaterThanOrEqualTo(30 * scale));
        expect(marks.weekLineStep * 7 * width, greaterThanOrEqualTo(20));
        expect(marks.monthStep * 28 * width, greaterThanOrEqualTo(70 * scale));
      }
    }
  });

  test("the weeks kept are the same wherever one looks from", () {
    List<DateTime> weeksFrom(DateTime from) =>
        ocptProductionWeekStarts(from: from, to: DateTime(2026, 4, 30), firstDayOfWeek: 1, step: 2);

    final wide = weeksFrom(DateTime(2026, 3));
    final narrow = weeksFrom(DateTime(2026, 4, 9));
    expect(wide, containsAllInOrder(narrow));
    expect(wide.every((day) => day.weekday == DateTime.monday), isTrue);
    expect(narrow.first.isAfter(DateTime(2026, 4, 9)), isFalse);
  });

  test("the months named start the year and cover what is seen", () {
    final months = ocptProductionMonthStarts(
      from: DateTime(2026, 5, 12),
      to: DateTime(2027, 2),
      step: 3,
    );

    expect(months, [DateTime(2026, 4), DateTime(2026, 7), DateTime(2026, 10), DateTime(2027)]);
  });
}
