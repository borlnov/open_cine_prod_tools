// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_timeline_marks.dart';

/// The months, and the weeks or the days, over the days of the production's timeline, only those on
/// screen being built.
class OcptProductionTimelineHeader extends StatelessWidget {
  /// The axis of the timeline.
  final OcptProductionScale scale;

  /// The horizontal scroll of the timeline.
  final ScrollController horizontal;

  /// The width of the part of the timeline on screen.
  final double viewport;

  /// The height of the header.
  final double height;

  /// Class constructor
  const OcptProductionTimelineHeader({
    super.key,
    required this.scale,
    required this.horizontal,
    required this.viewport,
    required this.height,
  });

  /// Build the header as an [AnimatedBuilder] on the scroll.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final monthFormat = DateFormat.yMMM(locale);
    final dayFormat = DateFormat.d(locale);
    // Counted from Sunday, as the localizations count it.
    final firstDayOfWeek = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    final marks = ocptProductionTimelineMarksOf(
      dayWidth: scale.dayWidth,
      textScale: MediaQuery.textScalerOf(context).scale(10) / 10,
    );
    final dayStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return SizedBox(
      height: height,
      child: AnimatedBuilder(
        animation: horizontal,
        builder: (context, _) {
          final offset = horizontal.hasClients ? horizontal.offset : horizontal.initialScrollOffset;
          final visible = ocptProductionVisibleDays(
            scale: scale,
            offset: offset,
            viewport: viewport,
          );
          final months = ocptProductionMonthStarts(
            from: visible.start,
            to: visible.deadline,
            step: marks.monthStep,
          );
          final weeks = ocptProductionWeekStarts(
            from: visible.start,
            to: visible.deadline,
            firstDayOfWeek: firstDayOfWeek,
            step: marks.weekLabelStep,
          ).where((week) => !week.isBefore(scale.firstDay));

          return Stack(
            children: [
              for (final month in months)
                Positioned(
                  left: scale.xOf(month),
                  width:
                      scale.xOf(DateTime(month.year, month.month + marks.monthStep)) -
                      scale.xOf(month),
                  top: 0,
                  height: height / 2,
                  child: ClipRect(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: theme.colorScheme.outlineVariant)),
                      ),
                      child: Padding(
                        // The name stays in sight while its month is scrolled through.
                        padding: EdgeInsets.only(
                          left:
                              6 + (offset - scale.xOf(month)).clamp(0, double.infinity).toDouble(),
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            monthFormat.format(month),
                            maxLines: 1,
                            softWrap: false,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (marks.numbersDays)
                for (
                  var day = visible.start;
                  !day.isAfter(visible.deadline);
                  day = ocptAddDays(day, 1)
                )
                  Positioned(
                    left: scale.xOf(day),
                    width: scale.dayWidth,
                    top: height / 2,
                    height: height / 2,
                    child: Center(child: Text(dayFormat.format(day), maxLines: 1, style: dayStyle)),
                  )
              else
                for (final day in weeks)
                  Positioned(
                    left: scale.xOf(day) + 4,
                    top: height / 2,
                    height: height / 2,
                    child: Center(child: Text(dayFormat.format(day), style: dayStyle)),
                  ),
            ],
          );
        },
      ),
    );
  }
}
