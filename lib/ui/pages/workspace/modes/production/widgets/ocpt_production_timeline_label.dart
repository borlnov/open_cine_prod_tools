// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_initials_avatar.dart';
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
            : "${DateFormat.MMMd(locale).format(milestone.date)} · $count";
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
            if (!isNarrow) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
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
                    OcptProductionTimelinePill(label: mark, color: color),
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
                    OcptProductionTimelinePeople(people: people),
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

/// The words marking a task late, or due after its milestone.
class OcptProductionTimelinePill extends StatelessWidget {
  /// The words.
  final String label;

  /// The colour of the outline and the tint.
  final Color color;

  /// Class constructor
  const OcptProductionTimelinePill({super.key, required this.label, required this.color});

  /// Build the pill as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      constraints: const BoxConstraints(maxWidth: 104),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurface),
      ),
    );
  }
}

/// The initials of the people on a task, three at most, overlapping.
class OcptProductionTimelinePeople extends StatelessWidget {
  /// The people.
  final List<OcptPerson> people;

  /// Class constructor
  const OcptProductionTimelinePeople({super.key, required this.people});

  /// Build the people as a [Tooltip] over a [Stack].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final shown = people.take(3).toList();

    return Tooltip(
      message: people.map((person) => ocptProductionPersonLabel(tr, person)).join(", "),
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          width: 20.0 + (shown.length - 1) * 14,
          height: 20,
          child: Stack(
            children: [
              for (var index = 0; index < shown.length; index++)
                Positioned(
                  left: index * 14,
                  child: OcptPersonInitialsAvatar(person: shown[index], radius: 10),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
