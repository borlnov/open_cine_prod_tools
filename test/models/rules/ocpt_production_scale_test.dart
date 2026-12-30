// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Build a shooting day on [date].
OcptShootingDay _day(
  DateTime date, {
  OcptShootingDayStatus status = OcptShootingDayStatus.planned,
}) => OcptShootingDay(
  id: "$date",
  date: date,
  dayNumber: 1,
  status: status,
  crewNote: "",
  weatherNote: "",
  notes: "",
);

/// Run the tests of the production's time scale.
void main() {
  final today = DateTime(2026, 4, 12);

  test("an empty plan shows this month and the next", () {
    final scale = ocptProductionScaleOf(
      plan: const OcptProductionPlan(milestones: [], tasks: []),
      shootingDays: const [],
      today: today,
      dayWidth: OcptProductionZoom.weeks.dayWidth,
    );

    expect(scale.firstDay, DateTime(2026, 4));
    expect(scale.lastDay, DateTime(2026, 5, 31));
    expect(scale.dayWidth, 22);
    expect(scale.width, 61 * 22);
  });

  test("the scale runs from the earliest date to the month after the latest", () {
    final scale = ocptProductionScaleOf(
      plan: OcptProductionPlan(
        milestones: [
          OcptMilestone(id: "m", name: "m", date: DateTime(2026, 12, 15), description: ""),
        ],
        tasks: [
          OcptTask(
            id: "t",
            title: "t",
            description: "",
            startDate: DateTime(2026, 2, 20),
            deadline: DateTime(2026, 3),
            status: OcptTaskStatus.toDo,
            milestoneId: null,
            assigneeIds: const [],
          ),
        ],
      ),
      shootingDays: [_day(DateTime(2027, 1, 3))],
      today: today,
      dayWidth: OcptProductionZoom.months.dayWidth,
    );

    expect(scale.firstDay, DateTime(2026, 2));
    expect(scale.lastDay, DateTime(2027, 2, 28));
    expect(scale.dayWidth, 7);
  });

  test("a place reads back as its day over ten years", () {
    for (final zoom in OcptProductionZoom.values) {
      final scale = OcptProductionScale(
        firstDay: DateTime(2026),
        lastDay: DateTime(2035, 12, 31),
        dayWidth: zoom.dayWidth,
      );

      for (var index = 0; index < 3652; index++) {
        final day = ocptAddDays(scale.firstDay, index);
        expect(scale.dayAt(scale.xOf(day)), day);
      }
    }
  });

  test("shooting days that follow each other make one span, cancelled ones none", () {
    final spans = ocptShootingSpans([
      _day(DateTime(2026, 9, 18)),
      _day(DateTime(2026, 9, 16), status: OcptShootingDayStatus.cancelled),
      _day(DateTime(2026, 9, 15)),
    ]);

    expect(spans, [
      (start: DateTime(2026, 9, 15), deadline: DateTime(2026, 9, 15)),
      (start: DateTime(2026, 9, 18), deadline: DateTime(2026, 9, 18)),
    ]);
    expect(
      ocptShootingSpans([
        _day(DateTime(2026, 10)),
        _day(DateTime(2026, 9, 30), status: OcptShootingDayStatus.shot),
      ]),
      [(start: DateTime(2026, 9, 30), deadline: DateTime(2026, 10))],
    );
  });
}
