// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_timeline_marks.dart';

/// Paint what lies across the rows of the production's timeline: behind them the week and day lines
/// and the shooting days, or over them the line of today. Only the part on screen is drawn.
class OcptProductionTimelineBackgroundPainter extends CustomPainter {
  /// The axis of the timeline.
  final OcptProductionScale scale;

  /// The horizontal scroll of the timeline.
  final ScrollController horizontal;

  /// The width of the part of the timeline on screen.
  final double viewport;

  /// The spans of the shooting days.
  final List<OcptTaskDates> shootingSpans;

  /// Today.
  final DateTime today;

  /// The day a week starts on, counted from Sunday.
  final int firstDayOfWeek;

  /// Which days and weeks have their line.
  final OcptProductionTimelineMarks marks;

  /// Whether this is the line of today, drawn over the rows.
  final bool isForeground;

  /// The colour of the lines, or of the line of today.
  final Color lineColor;

  /// The colour of the shooting days.
  final Color shootingColor;

  /// Class constructor
  OcptProductionTimelineBackgroundPainter({
    required this.scale,
    required this.horizontal,
    required this.viewport,
    required this.shootingSpans,
    required this.today,
    required this.firstDayOfWeek,
    required this.marks,
    required this.isForeground,
    required this.lineColor,
    required this.shootingColor,
  }) : super(repaint: horizontal);

  /// Paint the days on screen.
  @override
  void paint(Canvas canvas, Size size) {
    final offset = horizontal.hasClients ? horizontal.offset : horizontal.initialScrollOffset;
    final visible = ocptProductionVisibleDays(scale: scale, offset: offset, viewport: viewport);

    if (isForeground) {
      canvas.drawRect(
        Rect.fromLTWH(scale.xOf(today), 0, 2, size.height),
        Paint()..color = lineColor,
      );
      return;
    }

    for (final span in shootingSpans) {
      if (span.deadline.isBefore(visible.start) || span.start.isAfter(visible.deadline)) {
        continue;
      }
      final left = scale.xOf(span.start);
      final right = scale.xOf(ocptAddDays(span.deadline, 1));
      canvas
        ..drawRect(
          Rect.fromLTRB(left, 0, right, size.height),
          Paint()..color = shootingColor.withValues(alpha: 0.16),
        )
        ..drawRect(Rect.fromLTWH(left, 0, 1, size.height), Paint()..color = shootingColor)
        ..drawRect(Rect.fromLTWH(right - 1, 0, 1, size.height), Paint()..color = shootingColor);
    }

    if (marks.numbersDays) {
      final dayPaint = Paint()..color = lineColor.withValues(alpha: lineColor.a / 2);
      for (var day = visible.start; !day.isAfter(visible.deadline); day = ocptAddDays(day, 1)) {
        canvas.drawRect(Rect.fromLTWH(scale.xOf(day), 0, 1, size.height), dayPaint);
      }
    }

    final paint = Paint()..color = lineColor;
    for (final week in ocptProductionWeekStarts(
      from: visible.start,
      to: visible.deadline,
      firstDayOfWeek: firstDayOfWeek,
      step: marks.weekLineStep,
    )) {
      canvas.drawRect(Rect.fromLTWH(scale.xOf(week), 0, 1, size.height), paint);
    }
  }

  /// Repaint when anything drawn changes.
  @override
  bool shouldRepaint(OcptProductionTimelineBackgroundPainter oldDelegate) =>
      oldDelegate.scale != scale ||
      oldDelegate.viewport != viewport ||
      !listEquals(oldDelegate.shootingSpans, shootingSpans) ||
      oldDelegate.today != today ||
      oldDelegate.firstDayOfWeek != firstDayOfWeek ||
      oldDelegate.marks != marks ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.shootingColor != shootingColor;
}
