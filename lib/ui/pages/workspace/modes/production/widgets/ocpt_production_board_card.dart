// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_people.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_pill.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The card of one task on the board: its title, its milestone, the people on it, its deadline and
/// what is wrong with it.
class OcptProductionBoardCard extends StatelessWidget {
  /// The task.
  final OcptTask task;

  /// The milestone the task is under, or null when it has none.
  final OcptMilestone? milestone;

  /// The people on the task.
  final List<OcptPerson> people;

  /// The calendar day it is.
  final DateTime today;

  /// Whether the task is the one selected.
  final bool isSelected;

  /// Whether room is left at the top right for the menu of the card.
  final bool hasMenu;

  /// Called when the card is tapped, or null for the preview of a drag.
  final VoidCallback? onTap;

  /// Class constructor
  const OcptProductionBoardCard({
    super.key,
    required this.task,
    required this.milestone,
    required this.people,
    required this.today,
    required this.isSelected,
    required this.hasMenu,
    required this.onTap,
  });

  /// Build the card as a [Material].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tr = Tr.of(context);
    final locale = Localizations.localeOf(context).toString();
    final milestone = this.milestone;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final isLate = ocptTaskIsLate(task, today);
    final isAfter = !isLate && ocptTaskIsAfterMilestone(task, milestone);
    final mark = isLate
        ? tr.productionTimelineLatePill
        : (isAfter ? tr.productionTimelineAfterMilestonePill : null);
    final deadline = task.deadline.year == today.year
        ? DateFormat.MMMd(locale).format(task.deadline)
        : DateFormat.yMMMd(locale).format(task.deadline);
    final names = switch (people.length) {
      0 => tr.productionTimelineUnassignedTooltip,
      1 => ocptProductionPersonLabel(tr, people.single),
      _ => tr.productionBoardPeopleCount(people.length),
    };
    final radius = BorderRadius.circular(ocpt_theme.ocptRadiusMedium);

    return Material(
      color: isSelected
          ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.12), scheme.surface)
          : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: isSelected ? scheme.primary : scheme.outlineVariant,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        mouseCursor: ocpt_theme.ocptClickableCursor,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.only(right: hasMenu ? 28 : 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        ocptTaskTitleLabel(tr, task),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    OcptConflictRowMark(
                      tableName: "tasks",
                      rowId: task.id,
                      mode: OcptWorkspaceMode.production,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                milestone == null
                    ? tr.productionNoMilestoneGroup
                    : ocptMilestoneNameLabel(tr, milestone),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (people.isEmpty)
                    Icon(Icons.radio_button_unchecked, size: 18, color: scheme.onSurfaceVariant)
                  else
                    OcptProductionPeople(people: people),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(names, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    deadline,
                    semanticsLabel: tr.productionBoardDeadlineSemantics(deadline),
                    style: theme.textTheme.bodySmall,
                  ),
                  if (mark != null)
                    OcptProductionPill(
                      label: mark,
                      color: isLate ? scheme.error : ocptWarningColor(context),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
