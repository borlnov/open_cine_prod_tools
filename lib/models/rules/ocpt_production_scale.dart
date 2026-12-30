// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_place.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';

/// The narrowest a day of the timeline can be, in logical pixels.
const double ocptProductionMinDayWidth = 2.5;

/// The widest a day of the timeline can be, in logical pixels.
const double ocptProductionMaxDayWidth = 60;

/// The room the axis keeps before the earliest start of a task, for the knob of its bar, in logical
/// pixels.
const double _ocptProductionLeadRoom = 40;

/// What a press on a zoom button, or a notch of the wheel, multiplies or divides the width of a
/// day by.
const double ocptProductionZoomStep = 1.25;

/// Get [width] brought within what a day can be, the width of the weeks when it is no number.
double ocptProductionClampedDayWidth(double width) => width.isFinite
    ? width.clamp(ocptProductionMinDayWidth, ocptProductionMaxDayWidth)
    : ocptProductionWeeksDayWidth;

/// The time axis of the production's timeline: where each calendar day sits, from [firstDay] to
/// [lastDay].
class OcptProductionScale extends Equatable {
  /// The first day of the axis.
  final DateTime firstDay;

  /// The last day of the axis, included.
  final DateTime lastDay;

  /// The width of one day, in logical pixels.
  final double dayWidth;

  /// Get the width of the whole axis.
  double get width => (ocptDaysBetween(firstDay, lastDay) + 1) * dayWidth;

  /// Class constructor
  const OcptProductionScale({
    required this.firstDay,
    required this.lastDay,
    required this.dayWidth,
  });

  /// Get the place where [day] starts.
  double xOf(DateTime day) => ocptDaysBetween(firstDay, day) * dayWidth;

  /// Get the day the place [x] falls on.
  DateTime dayAt(double x) => ocptAddDays(firstDay, (x / dayWidth).floor());

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [firstDay, lastDay, dayWidth];
}

/// Get the axis of a timeline showing [plan] and [shootingDays], a day being [dayWidth] wide: from
/// the first day of the month of the earliest date, a little before the earliest start of a task,
/// to the end of the month following the latest one, [today] included.
OcptProductionScale ocptProductionScaleOf({
  required OcptProductionPlan plan,
  required List<OcptShootingDay> shootingDays,
  required DateTime today,
  required double dayWidth,
}) {
  var earliest = today;
  var latest = today;
  final leadDays = (_ocptProductionLeadRoom / dayWidth).ceil();
  for (final task in plan.tasks) {
    final lead = ocptAddDays(task.startDate, -leadDays);
    if (lead.isBefore(earliest)) {
      earliest = lead;
    }
  }
  for (final date in [
    for (final milestone in plan.milestones) milestone.date,
    for (final task in plan.tasks) ...[task.startDate, task.deadline],
    for (final span in ocptShootingSpans(shootingDays)) ...[span.start, span.deadline],
  ]) {
    if (date.isBefore(earliest)) {
      earliest = date;
    }
    if (date.isAfter(latest)) {
      latest = date;
    }
  }

  return OcptProductionScale(
    firstDay: DateTime(earliest.year, earliest.month),
    lastDay: DateTime(latest.year, latest.month + 2, 0),
    dayWidth: dayWidth,
  );
}

/// Get the spans of the days of [shootingDays] that are not cancelled, days following each other
/// making one span, the earliest span first.
List<OcptTaskDates> ocptShootingSpans(Iterable<OcptShootingDay> shootingDays) {
  final dates = [
    for (final day in shootingDays)
      if (day.status != OcptShootingDayStatus.cancelled) ocptDayOf(day.date),
  ]..sort();

  final spans = <OcptTaskDates>[];
  for (final date in dates) {
    if (spans.isNotEmpty && ocptDaysBetween(spans.last.deadline, date) <= 1) {
      spans.last = (start: spans.last.start, deadline: date);
    } else {
      spans.add((start: date, deadline: date));
    }
  }

  return spans;
}

/// Get how far the timeline is scrolled to show [today] at the first third of a [viewport] wide
/// window on [scale].
double ocptProductionTodayOffset({
  required OcptProductionScale scale,
  required DateTime today,
  required double viewport,
}) => _withinAxis(scale, viewport, scale.xOf(today) - viewport / 3);

/// Get how far the timeline is scrolled once [previous] became [next]: a change of zoom keeps the
/// day at the centre of the [viewport] in place, and a change of the first day keeps the days on
/// screen where they are.
double ocptProductionKeptOffset({
  required OcptProductionScale previous,
  required OcptProductionScale next,
  required double offset,
  required double viewport,
}) {
  final shift = ocptDaysBetween(next.firstDay, previous.firstDay);
  if (previous.dayWidth == next.dayWidth) {
    return _withinAxis(next, viewport, offset + shift * next.dayWidth);
  }

  final centre = (offset + viewport / 2) / previous.dayWidth + shift;
  return _withinAxis(next, viewport, centre * next.dayWidth - viewport / 2);
}

/// Get the first and last days of [scale] seen through a [viewport] wide window scrolled by
/// [offset].
OcptTaskDates ocptProductionVisibleDays({
  required OcptProductionScale scale,
  required double offset,
  required double viewport,
}) {
  final first = scale.dayAt(offset.clamp(0, scale.width));
  final last = scale.dayAt((offset + viewport).clamp(0, scale.width));
  return (start: first, deadline: last.isAfter(scale.lastDay) ? scale.lastDay : last);
}

/// Get the place the point [x] of [scale] is at, scrolled [rowsOffset] down.
OcptProductionTimelinePlace ocptProductionPlaceAt({
  required OcptProductionScale scale,
  required double x,
  double rowsOffset = 0,
}) {
  final days = x / scale.dayWidth;
  return OcptProductionTimelinePlace(
    day: scale.dayAt(x),
    dayFraction: days - days.floorToDouble(),
    rowsOffset: rowsOffset,
  );
}

/// Get the point of [scale] where [place] is.
double ocptProductionXOfPlace({
  required OcptProductionScale scale,
  required OcptProductionTimelinePlace place,
}) => scale.xOf(place.day) + place.dayFraction * scale.dayWidth;

/// Get [offset] brought within what [scale] can be scrolled by in a [viewport] wide window.
double _withinAxis(OcptProductionScale scale, double viewport, double offset) =>
    offset.clamp(0, math.max(0, scale.width - viewport)).toDouble();
