// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_drag_handle.dart';

/// Run the tests of the rules of the timeline's gestures and scrolling.
void main() {
  final dates = (start: DateTime(2026, 4, 10), deadline: DateTime(2026, 4, 12));

  test("a drag moves both dates, or one edge which never crosses the other", () {
    expect(ocptDraggedDates(dates, OcptProductionDragHandle.move, 3), (
      start: DateTime(2026, 4, 13),
      deadline: DateTime(2026, 4, 15),
    ));
    expect(ocptDraggedDates(dates, OcptProductionDragHandle.start, 9), (
      start: DateTime(2026, 4, 12),
      deadline: DateTime(2026, 4, 12),
    ));
    expect(ocptDraggedDates(dates, OcptProductionDragHandle.deadline, -9), (
      start: DateTime(2026, 4, 10),
      deadline: DateTime(2026, 4, 10),
    ));
  });

  final scale = OcptProductionScale(
    firstDay: DateTime(2026, 3),
    lastDay: DateTime(2026, 5, 31),
    dayWidth: 22,
  );

  test("today is put at the first third, within the axis", () {
    final today = DateTime(2026, 4, 12);
    expect(
      ocptProductionTodayOffset(scale: scale, today: today, viewport: 600),
      scale.xOf(today) - 200,
    );
    expect(ocptProductionTodayOffset(scale: scale, today: DateTime(2026, 3), viewport: 600), 0);
  });

  test("a zoom keeps the day at the centre, and an earlier start the days on screen", () {
    final zoomed = OcptProductionScale(
      firstDay: scale.firstDay,
      lastDay: scale.lastDay,
      dayWidth: 7,
    );
    final offset = ocptProductionKeptOffset(
      previous: scale,
      next: zoomed,
      offset: 660,
      viewport: 220,
    );
    expect((offset + 110) / 7, closeTo((660 + 110) / 22, 0.001));

    final earlier = OcptProductionScale(
      firstDay: DateTime(2026, 2),
      lastDay: scale.lastDay,
      dayWidth: 22,
    );
    expect(
      ocptProductionKeptOffset(previous: scale, next: earlier, offset: 100, viewport: 600),
      100 + 28 * 22,
    );
  });

  test("only the days in view are visible, however long the axis", () {
    final long = OcptProductionScale(
      firstDay: DateTime(2026),
      lastDay: DateTime(2036, 12, 31),
      dayWidth: 22,
    );
    final visible = ocptProductionVisibleDays(scale: long, offset: 2200, viewport: 220);
    expect(visible.start, ocptAddDays(DateTime(2026), 100));
    expect(ocptDaysBetween(visible.start, visible.deadline), 10);
    expect(
      ocptProductionVisibleDays(scale: long, offset: long.width, viewport: 220).deadline,
      DateTime(2036, 12, 31),
    );
  });
}
