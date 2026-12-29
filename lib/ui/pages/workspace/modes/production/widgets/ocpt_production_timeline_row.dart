// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar_style.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The part of one row of the production's timeline drawn over the days: the bar of a task, or the
/// diamond of a milestone and, folded, the span of its tasks.
class OcptProductionTimelineRow extends StatelessWidget {
  /// The row.
  final OcptProductionRow row;

  /// The mode's state.
  final OcptProductionState state;

  /// The timeline's state.
  final OcptProductionTimelineState timeline;

  /// The axis of the timeline.
  final OcptProductionScale scale;

  /// The height of the row.
  final double height;

  /// The horizontal scroll of the timeline.
  final ScrollController horizontal;

  /// The width of the part of the timeline on screen.
  final double viewport;

  /// Called with the id of the task selected.
  final ValueChanged<String> onTaskSelected;

  /// Called with the id of the milestone selected.
  final ValueChanged<String> onMilestoneSelected;

  /// Class constructor
  const OcptProductionTimelineRow({
    super.key,
    required this.row,
    required this.state,
    required this.timeline,
    required this.scale,
    required this.height,
    required this.horizontal,
    required this.viewport,
    required this.onTaskSelected,
    required this.onMilestoneSelected,
  });

  /// Build the row as a [Container].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tr = Tr.of(context);
    final locale = Localizations.localeOf(context).toString();
    final row = this.row;
    final selectionId = state.selection?.id;
    final rowId = switch (row) {
      OcptProductionMilestoneRow(:final milestone) => milestone?.id,
      OcptProductionTaskRow(:final task) => task.id,
    };
    final isSelected = rowId != null && rowId == selectionId;
    final children = <Widget>[];

    OcptTaskDates shownDatesOf(OcptTask task) =>
        timeline.previewOf(task.id) ?? ocptTaskShownDates(task);

    String? dragLabelOf(String id, OcptTaskDates dates, {required bool isMilestone}) {
      if (timeline.drag?.rowId != id) {
        return null;
      }
      final format = DateFormat.MMMd(locale);
      return isMilestone
          ? format.format(dates.deadline)
          : tr.productionTimelineDateRange(
              format.format(dates.start),
              format.format(dates.deadline),
            );
    }

    switch (row) {
      case OcptProductionMilestoneRow(:final milestone, :final tasks, :final isCollapsed):
        if (isCollapsed && tasks.isNotEmpty) {
          final spans = tasks.map(shownDatesOf).toList();
          final start = spans.map((span) => span.start).reduce((a, b) => b.isBefore(a) ? b : a);
          final end = spans.map((span) => span.deadline).reduce((a, b) => b.isAfter(a) ? b : a);
          children.add(
            Positioned(
              key: const ValueKey("summary"),
              left: scale.xOf(start),
              width: (ocptDaysBetween(start, end) + 1) * scale.dayWidth,
              top: height / 2 - 2,
              height: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          );
        }
        if (milestone != null) {
          final preview = timeline.previewOf(milestone.id);
          final dates = preview ?? (start: milestone.date, deadline: milestone.date);
          children.add(
            Positioned.fill(
              child: OcptConflictsBuilder(
                builder: (context, conflicts) => OcptProductionTimelineBar(
                  rowId: milestone.id,
                  isMilestone: true,
                  scale: scale,
                  dates: dates,
                  style: null,
                  semanticsLabel: _withConflicts(
                    tr,
                    conflicts,
                    "milestones",
                    milestone.id,
                    tr.productionTimelineMilestoneSemantics(
                      ocptMilestoneNameLabel(tr, milestone),
                      DateFormat.yMMMd(locale).format(dates.deadline),
                    ),
                  ),
                  dragLabel: dragLabelOf(milestone.id, dates, isMilestone: true),
                  isSelected: isSelected,
                  isEditable: !state.isPreviewingVersion,
                  rowHeight: height,
                  horizontal: horizontal,
                  viewport: viewport,
                  onSelected: () => onMilestoneSelected(milestone.id),
                ),
              ),
            ),
          );
        }
      case OcptProductionTaskRow(:final task, :final milestone):
        final dates = shownDatesOf(task);
        final shown = OcptTask(
          id: task.id,
          title: task.title,
          description: task.description,
          startDate: dates.start,
          deadline: dates.deadline,
          status: task.status,
          milestoneId: task.milestoneId,
          assigneeIds: task.assigneeIds,
        );
        final milestoneDate = milestone == null
            ? null
            : timeline.previewOf(milestone.id)?.deadline ?? milestone.date;
        final daysLate = ocptTaskDaysLate(shown, state.today);
        final isAfter = milestoneDate != null && ocptDaysBetween(milestoneDate, dates.deadline) > 0;
        final dateFormat = DateFormat.yMMMd(locale);

        if (milestoneDate != null) {
          children.add(
            Positioned(
              key: const ValueKey("milestone-line"),
              left: scale.xOf(milestoneDate) + scale.dayWidth / 2,
              top: 0,
              bottom: 0,
              width: 1,
              child: CustomPaint(painter: _DashedLinePainter(color: scheme.onSurfaceVariant)),
            ),
          );
        }
        children.add(
          Positioned.fill(
            key: const ValueKey("task"),
            child: OcptConflictsBuilder(
              builder: (context, conflicts) => OcptProductionTimelineBar(
                rowId: task.id,
                isMilestone: false,
                scale: scale,
                dates: dates,
                style: OcptProductionTimelineBarStyle.of(
                  context,
                  status: task.status,
                  isLate: daysLate > 0,
                  isAfterMilestone: isAfter,
                ),
                semanticsLabel: _withConflicts(
                  tr,
                  conflicts,
                  "tasks",
                  task.id,
                  [
                    tr.productionTimelineBarSemantics(
                      ocptTaskTitleLabel(tr, task),
                      dateFormat.format(dates.start),
                      dateFormat.format(dates.deadline),
                      ocptTaskStatusLabel(tr, task.status),
                    ),
                    if (daysLate > 0) tr.productionTaskLateNote(daysLate),
                    if (isAfter) tr.productionTimelineAfterMilestonePill,
                  ].join(", "),
                ),
                dragLabel: dragLabelOf(task.id, dates, isMilestone: false),
                isSelected: isSelected,
                isEditable: !state.isPreviewingVersion,
                rowHeight: height,
                horizontal: horizontal,
                viewport: viewport,
                onSelected: () => onTaskSelected(task.id),
              ),
            ),
          ),
        );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isSelected
            ? scheme.primary.withValues(alpha: 0.14)
            : (row is OcptProductionMilestoneRow
                  ? scheme.surfaceContainerHigh.withValues(alpha: 0.4)
                  : null),
        border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: Stack(clipBehavior: Clip.none, children: children),
    );
  }

  /// Get [label] followed by the words of the conflict mark of the row [rowId] of [tableName],
  /// when it has one.
  String _withConflicts(
    Tr tr,
    OcptConflictsState conflicts,
    String tableName,
    String rowId,
    String label,
  ) {
    final count = ocptConflictMarkCount(
      conflicts,
      tableName,
      rowId,
      null,
      OcptWorkspaceMode.production,
    );

    return count == 0 ? label : "$label, ${tr.conflictRowMarkTooltip(count)}";
  }
}

/// Paint the dashed line of the day of a task's milestone.
class _DashedLinePainter extends CustomPainter {
  /// The colour of the dashes.
  final Color color;

  /// Class constructor
  const _DashedLinePainter({required this.color});

  /// Paint the dashes from top to bottom.
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = 0.0; y < size.height; y += 6) {
      canvas.drawRect(Rect.fromLTWH(0, y, 1, 3), paint);
    }
  }

  /// Repaint when the colour changes.
  @override
  bool shouldRepaint(_DashedLinePainter oldDelegate) => oldDelegate.color != color;
}
