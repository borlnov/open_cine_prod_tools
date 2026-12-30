// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_people.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_pill.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The name of one row of the production's timeline: a group's heading with its fold button, or a
/// task's title with its marks and the people on it.
///
/// Narrow, the date, the counts and the people are left out, and the marks are icons whose words
/// are still read out.
class OcptProductionTimelineLabel extends StatelessWidget {
  /// The row.
  final OcptProductionRow row;

  /// The mode's state.
  final OcptProductionState state;

  /// Whether the column is narrow.
  final bool isNarrow;

  /// Called to fold or unfold the group of this id, null naming the group of no milestone.
  final ValueChanged<String?> onFoldToggled;

  /// Called with the id of the task tapped.
  final ValueChanged<String> onTaskSelected;

  /// Called with the id of the milestone tapped.
  final ValueChanged<String> onMilestoneSelected;

  /// Class constructor
  const OcptProductionTimelineLabel({
    super.key,
    required this.row,
    required this.state,
    required this.isNarrow,
    required this.onFoldToggled,
    required this.onTaskSelected,
    required this.onMilestoneSelected,
  });

  /// Build the label as an [InkWell] or a [Row] in a [Material].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tr = Tr.of(context);
    final row = this.row;
    final rowId = switch (row) {
      OcptProductionMilestoneRow(:final milestone) => milestone?.id,
      OcptProductionTaskRow(:final task) => task.id,
    };
    final isSelected = rowId != null && rowId == state.selection?.id;
    final style = theme.textTheme.bodySmall;
    final Widget content;

    switch (row) {
      case OcptProductionMilestoneRow(
        :final milestone,
        :final isCollapsed,
        :final doneCount,
        :final taskCount,
      ):
        final name = milestone == null
            ? tr.productionNoMilestoneGroup
            : ocptMilestoneNameLabel(tr, milestone);
        final count = "$doneCount/$taskCount";
        final locale = Localizations.localeOf(context).toString();
        final detail = milestone == null
            ? count
            : "${ocptProductionDayLabel(locale, milestone.date, today: state.today)} · $count";
        content = Row(
          children: [
            const SizedBox(width: 2),
            IconButton(
              onPressed: () => onFoldToggled(milestone?.id),
              tooltip: isCollapsed
                  ? tr.productionTimelineUnfoldTooltip(name)
                  : tr.productionTimelineFoldTooltip(name),
              icon: Icon(isCollapsed ? Icons.chevron_right : Icons.expand_more, size: 16),
            ),
            Expanded(
              child: InkWell(
                onTap: milestone == null ? null : () => onMilestoneSelected(milestone.id),
                child: SizedBox.expand(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
            if (milestone != null)
              OcptConflictRowMark(
                tableName: "milestones",
                rowId: milestone.id,
                mode: OcptWorkspaceMode.production,
              ),
            if (!isNarrow) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                // Wide enough for a date with its year and the count.
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ],
        );
      case OcptProductionTaskRow(:final task, :final milestone):
        final isLate = ocptTaskIsLate(task, state.today);
        final isAfter = !isLate && ocptTaskIsAfterMilestone(task, milestone);
        final mark = isLate
            ? tr.productionTimelineLatePill
            : (isAfter ? tr.productionTimelineAfterMilestonePill : null);
        final color = isLate ? scheme.error : ocptWarningColor(context);
        final people = [
          for (final person in state.people)
            if (task.assigneeIds.contains(person.id)) person,
        ];
        content = InkWell(
          onTap: () => onTaskSelected(task.id),
          child: Padding(
            padding: EdgeInsets.only(left: isNarrow ? 12 : 34, right: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    ocptTaskTitleLabel(tr, task),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                OcptConflictRowMark(
                  tableName: "tasks",
                  rowId: task.id,
                  mode: OcptWorkspaceMode.production,
                ),
                if (mark != null) ...[
                  const SizedBox(width: 6),
                  if (isNarrow)
                    Icon(
                      isLate ? Icons.error_outline : Icons.flag_outlined,
                      size: 16,
                      color: color,
                      semanticLabel: mark,
                    )
                  else
                    OcptProductionPill(label: mark, color: color),
                ],
                if (!isNarrow) ...[
                  const SizedBox(width: 6),
                  if (people.isEmpty)
                    Tooltip(
                      message: tr.productionTimelineUnassignedTooltip,
                      child: Icon(
                        Icons.radio_button_unchecked,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  else
                    OcptProductionPeople(people: people),
                ],
              ],
            ),
          ),
        );
    }

    return Material(
      color: isSelected
          ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.2), scheme.surface)
          : (row is OcptProductionMilestoneRow ? scheme.surfaceContainer : scheme.surface),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
        ),
        child: content,
      ),
    );
  }
}
