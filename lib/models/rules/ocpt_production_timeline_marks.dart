// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';

/// The room a day needs to hold its number, at a text scale of 1.
const double _dayLabelRoom = 20;

/// The room a week needs for the number of its first day, at a text scale of 1.
const double _weekLabelRoom = 30;

/// The closest two lines of weeks are drawn.
const double _weekLineRoom = 20;

/// The room a month needs for its name and year, at a text scale of 1.
const double _monthLabelRoom = 72;

/// The fewest days a month lasts.
const int _shortestMonth = 28;

/// What of the calendar is written and drawn on the production's timeline at one width of a day.
class OcptProductionTimelineMarks extends Equatable {
  /// Whether every day is numbered and separated, rather than the weeks only.
  final bool numbersDays;

  /// One week out of this many is numbered, when the days are not.
  final int weekLabelStep;

  /// One week out of this many has its line.
  final int weekLineStep;

  /// One month out of this many is named, the name covering them all.
  final int monthStep;

  /// Class constructor
  const OcptProductionTimelineMarks({
    required this.numbersDays,
    required this.weekLabelStep,
    required this.weekLineStep,
    required this.monthStep,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [numbersDays, weekLabelStep, weekLineStep, monthStep];
}

/// Get what is written and drawn when a day is [dayWidth] wide and the text [textScale] times its
/// size: as much as fits without two labels or two lines touching.
OcptProductionTimelineMarks ocptProductionTimelineMarksOf({
  required double dayWidth,
  double textScale = 1,
}) {
  int firstFitting(List<int> steps, double length, double room) =>
      steps.firstWhere((step) => step * length >= room, orElse: () => steps.last);

  final weekWidth = DateTime.daysPerWeek * dayWidth;
  return OcptProductionTimelineMarks(
    numbersDays: dayWidth >= _dayLabelRoom * textScale,
    weekLabelStep: firstFitting(const [1, 2, 4, 8], weekWidth, _weekLabelRoom * textScale),
    weekLineStep: firstFitting(const [1, 2, 4], weekWidth, _weekLineRoom),
    monthStep: firstFitting(
      const [1, 2, 3, 6, 12],
      _shortestMonth * dayWidth,
      _monthLabelRoom * textScale,
    ),
  );
}

/// Get the first days of the weeks from the one holding [from] to the last starting by [to], one
/// every [step] weeks, a week starting on [firstDayOfWeek], counted from Sunday.
///
/// The weeks kept are the same whatever [from] is, so that scrolling does not change them.
List<DateTime> ocptProductionWeekStarts({
  required DateTime from,
  required DateTime to,
  required int firstDayOfWeek,
  required int step,
}) {
  // A Sunday, moved to the day the weeks start on.
  final origin = ocptAddDays(DateTime(2000, 1, 2), firstDayOfWeek);
  var week = ocptAddDays(from, -(ocptDaysBetween(origin, from) % DateTime.daysPerWeek));
  while (ocptDaysBetween(origin, week) ~/ DateTime.daysPerWeek % step != 0) {
    week = ocptAddDays(week, -DateTime.daysPerWeek);
  }

  final weeks = <DateTime>[];
  while (!week.isAfter(to)) {
    weeks.add(week);
    week = ocptAddDays(week, step * DateTime.daysPerWeek);
  }
  return weeks;
}

/// Get the first days of the months named from [from] to [to], one every [step] months, the first
/// being the one [from] falls under, and January always one of them.
List<DateTime> ocptProductionMonthStarts({
  required DateTime from,
  required DateTime to,
  required int step,
}) {
  var month = DateTime(from.year, from.month - (from.month - 1) % step);
  final months = <DateTime>[];
  while (!month.isAfter(to)) {
    months.add(month);
    month = DateTime(month.year, month.month + step);
  }
  return months;
}
