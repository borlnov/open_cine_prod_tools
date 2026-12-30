// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_drag_handle.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// The days a task runs over: from `start` to `deadline`, both included.
typedef OcptTaskDates = ({DateTime start, DateTime deadline});

/// The number of days a new task runs over, today included.
const int _ocptNewTaskDayCount = 7;

/// Get the calendar day [moment] falls on, at midnight.
DateTime ocptDayOf(DateTime moment) => DateTime(moment.year, moment.month, moment.day);

/// Get the calendar day [days] days after [day], or before it when [days] is negative.
///
/// Counted on the calendar, never as a duration: a day of 23 or 25 hours is still one day.
DateTime ocptAddDays(DateTime day, int days) => DateTime(day.year, day.month, day.day + days);

/// Get the number of calendar days from [from] to [to], negative when [to] comes first.
int ocptDaysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Get the number of days [task] is late by on [today], 0 when it is not late.
///
/// A task is late while it is unfinished and its deadline is before [today].
int ocptTaskDaysLate(OcptTask task, DateTime today) {
  if (task.status == OcptTaskStatus.done) {
    return 0;
  }

  final days = ocptDaysBetween(task.deadline, today);
  return days > 0 ? days : 0;
}

/// Tell whether [task] is late on [today].
bool ocptTaskIsLate(OcptTask task, DateTime today) => ocptTaskDaysLate(task, today) > 0;

/// Tell whether the deadline of [task] falls after the day of [milestone], finished or not.
bool ocptTaskIsAfterMilestone(OcptTask task, OcptMilestone? milestone) =>
    milestone != null && ocptDaysBetween(milestone.date, task.deadline) > 0;

/// Get the dates [task] is shown on: a start after the deadline, which two replicas can leave
/// behind, is brought back to the deadline.
OcptTaskDates ocptTaskShownDates(OcptTask task) => (
  start: task.startDate.isAfter(task.deadline) ? task.deadline : task.startDate,
  deadline: task.deadline,
);

/// Move [dates] by [days] days, keeping their length.
OcptTaskDates ocptMoveTask(OcptTaskDates dates, int days) =>
    (start: ocptAddDays(dates.start, days), deadline: ocptAddDays(dates.deadline, days));

/// Move the start of [dates] by [days] days, never past the deadline.
OcptTaskDates ocptResizeTaskStart(OcptTaskDates dates, int days) {
  final start = ocptAddDays(dates.start, days);
  return (start: start.isAfter(dates.deadline) ? dates.deadline : start, deadline: dates.deadline);
}

/// Move the deadline of [dates] by [days] days, never before the start.
OcptTaskDates ocptResizeTaskDeadline(OcptTaskDates dates, int days) {
  final deadline = ocptAddDays(dates.deadline, days);
  return (start: dates.start, deadline: deadline.isBefore(dates.start) ? dates.start : deadline);
}

/// Set the start of [dates] to [start], pushing the deadline to it when it comes later.
OcptTaskDates ocptTaskDatesWithStart(OcptTaskDates dates, DateTime start) =>
    (start: start, deadline: start.isAfter(dates.deadline) ? start : dates.deadline);

/// Set the deadline of [dates] to [deadline], pulling the start to it when it comes earlier.
OcptTaskDates ocptTaskDatesWithDeadline(OcptTaskDates dates, DateTime deadline) =>
    (start: deadline.isBefore(dates.start) ? deadline : dates.start, deadline: deadline);

/// Get the dates of a task created on [today], under [milestone] if any: one week from [today],
/// stopping at the milestone when it is still to come.
OcptTaskDates ocptNewTaskDates({required DateTime today, OcptMilestone? milestone}) {
  final start = ocptDayOf(today);
  var deadline = ocptAddDays(start, _ocptNewTaskDayCount - 1);
  if (milestone != null && milestone.date.isAfter(start) && milestone.date.isBefore(deadline)) {
    deadline = ocptDayOf(milestone.date);
  }

  return (start: start, deadline: deadline);
}

/// Get what [dates] become when [handle] is dragged by [days] days.
OcptTaskDates ocptDraggedDates(OcptTaskDates dates, OcptProductionDragHandle handle, int days) =>
    switch (handle) {
      OcptProductionDragHandle.move => ocptMoveTask(dates, days),
      OcptProductionDragHandle.start => ocptResizeTaskStart(dates, days),
      OcptProductionDragHandle.deadline => ocptResizeTaskDeadline(dates, days),
    };
