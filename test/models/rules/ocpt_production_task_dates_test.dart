// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Build a task from [start] to [deadline] in the state [status].
OcptTask _task({
  required DateTime start,
  required DateTime deadline,
  OcptTaskStatus status = OcptTaskStatus.toDo,
}) => OcptTask(
  id: "task",
  title: "Task",
  description: "",
  startDate: start,
  deadline: deadline,
  status: status,
  milestoneId: null,
  assigneeIds: const [],
);

/// Build a milestone on [date].
OcptMilestone _milestone(DateTime date) =>
    OcptMilestone(id: "milestone", name: "Milestone", date: date, description: "");

/// Run the tests of the production's task dates.
void main() {
  final today = DateTime(2026, 4, 12);

  group("lateness", () {
    test("a deadline today is not late", () {
      final task = _task(start: DateTime(2026, 4), deadline: today);

      expect(ocptTaskIsLate(task, today), isFalse);
      expect(ocptTaskDaysLate(task, today), 0);
    });

    test("a deadline yesterday is late by one day", () {
      final task = _task(start: DateTime(2026, 4), deadline: DateTime(2026, 4, 11));

      expect(ocptTaskIsLate(task, today), isTrue);
      expect(ocptTaskDaysLate(task, today), 1);
    });

    test("a finished task is never late", () {
      final task = _task(
        start: DateTime(2026, 4),
        deadline: DateTime(2026, 4, 11),
        status: OcptTaskStatus.done,
      );

      expect(ocptTaskIsLate(task, today), isFalse);
      expect(ocptTaskDaysLate(task, today), 0);
    });

    test("the time of day does not count", () {
      final task = _task(start: DateTime(2026, 4), deadline: today);

      expect(ocptTaskIsLate(task, DateTime(2026, 4, 12, 23, 59)), isFalse);
    });

    test("a day lost to daylight saving still counts as one day", () {
      final task = _task(start: DateTime(2026, 3), deadline: DateTime(2026, 3, 28));

      expect(ocptTaskDaysLate(task, DateTime(2026, 3, 30)), 2);
    });
  });

  test("a task is after its milestone when its deadline passes it, finished or not", () {
    final milestone = _milestone(DateTime(2026, 4, 10));
    final after = _task(
      start: DateTime(2026, 4),
      deadline: DateTime(2026, 4, 11),
      status: OcptTaskStatus.done,
    );
    final onIt = _task(start: DateTime(2026, 4), deadline: DateTime(2026, 4, 10));

    expect(ocptTaskIsAfterMilestone(after, milestone), isTrue);
    expect(ocptTaskIsAfterMilestone(onIt, milestone), isFalse);
    expect(ocptTaskIsAfterMilestone(after, null), isFalse);
  });

  test("a start after the deadline is shown as the deadline day alone", () {
    final task = _task(start: DateTime(2026, 4, 20), deadline: DateTime(2026, 4, 12));

    expect(ocptTaskShownDates(task), (start: today, deadline: today));
  });

  group("moves", () {
    final dates = (start: DateTime(2026, 3, 28), deadline: DateTime(2026, 4));

    test("moving over a clock change keeps the days and the length", () {
      final moved = ocptMoveTask(dates, 2);

      expect(moved, (start: DateTime(2026, 3, 30), deadline: DateTime(2026, 4, 3)));
      expect(ocptDaysBetween(moved.start, moved.deadline), 4);
    });

    test("the start never passes the deadline", () {
      expect(ocptResizeTaskStart(dates, 2).start, DateTime(2026, 3, 30));
      expect(ocptResizeTaskStart(dates, 30), (start: dates.deadline, deadline: dates.deadline));
    });

    test("the deadline never passes under the start", () {
      expect(ocptResizeTaskDeadline(dates, 1).deadline, DateTime(2026, 4, 2));
      expect(ocptResizeTaskDeadline(dates, -30), (start: dates.start, deadline: dates.start));
    });

    test("a typed start after the deadline pushes it", () {
      final typed = ocptTaskDatesWithStart(dates, DateTime(2026, 5, 2));

      expect(typed, (start: DateTime(2026, 5, 2), deadline: DateTime(2026, 5, 2)));
      expect(ocptTaskDatesWithStart(dates, DateTime(2026, 3)).deadline, dates.deadline);
    });

    test("a typed deadline before the start pulls it", () {
      final typed = ocptTaskDatesWithDeadline(dates, DateTime(2026, 3, 2));

      expect(typed, (start: DateTime(2026, 3, 2), deadline: DateTime(2026, 3, 2)));
      expect(ocptTaskDatesWithDeadline(dates, DateTime(2026, 5)).start, dates.start);
    });
  });

  group("new task", () {
    test("runs from today for seven days", () {
      expect(ocptNewTaskDates(today: today), (start: today, deadline: DateTime(2026, 4, 18)));
    });

    test("does not pass a milestone to come", () {
      final dates = ocptNewTaskDates(today: today, milestone: _milestone(DateTime(2026, 4, 14)));

      expect(dates, (start: today, deadline: DateTime(2026, 4, 14)));
    });

    test("ignores a milestone already passed", () {
      final dates = ocptNewTaskDates(today: today, milestone: _milestone(DateTime(2026, 4, 2)));

      expect(dates.deadline, DateTime(2026, 4, 18));
    });
  });
}
