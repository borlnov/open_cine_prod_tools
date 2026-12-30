// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_date_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_delete_action.dart';

/// The sheet of a milestone. Every callback is null when the plan may not be written to, and what
/// it would change is then read out.
class OcptProductionMilestoneSheet extends StatelessWidget {
  /// The milestone shown.
  final OcptMilestone milestone;

  /// How many tasks come under the milestone.
  final int taskCount;

  /// How many of them are done.
  final int doneCount;

  /// The day the countdown is counted from.
  final DateTime today;

  /// The name to show.
  final String name;

  /// The description to show.
  final String description;

  /// Asks the name to take the focus, see [OcptResourcesSheetField.focusRequest].
  final Object? nameFocusRequest;

  /// Called once the name took the focus.
  final VoidCallback? onNameFocused;

  /// Called with the name typed.
  final ValueChanged<String>? onNameChanged;

  /// Called with the description typed.
  final ValueChanged<String>? onDescriptionChanged;

  /// Called with the date picked.
  final ValueChanged<DateTime>? onDateChanged;

  /// Called when a task under the milestone is asked for.
  final VoidCallback? onTaskCreationRequested;

  /// Called when deleting the milestone is asked for.
  final VoidCallback? onDeletionRequested;

  /// Class constructor
  const OcptProductionMilestoneSheet({
    super.key,
    required this.milestone,
    required this.taskCount,
    required this.doneCount,
    required this.today,
    required this.name,
    required this.description,
    required this.nameFocusRequest,
    required this.onNameFocused,
    required this.onNameChanged,
    required this.onDescriptionChanged,
    required this.onDateChanged,
    required this.onTaskCreationRequested,
    required this.onDeletionRequested,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final onDateChanged = this.onDateChanged;
    final onTaskCreationRequested = this.onTaskCreationRequested;
    final onDeletionRequested = this.onDeletionRequested;
    final days = ocptDaysBetween(today, milestone.date);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          tr.productionMilestoneSheetLabel,
          style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        OcptConflictInspectorGroup(
          tableName: "milestones",
          rowId: milestone.id,
          mode: OcptWorkspaceMode.production,
        ),
        OcptResourcesSheetField(
          ownerId: milestone.id,
          conflictTableName: "milestones",
          conflictColumnName: "name",
          label: "",
          value: name,
          hintText: tr.productionUnnamedMilestone,
          textStyle: theme.textTheme.titleMedium,
          onChanged: onNameChanged,
          focusRequest: nameFocusRequest,
          onFocusRequestTaken: onNameFocused,
        ),
        OcptConflictFieldTint(
          tableName: "milestones",
          rowId: milestone.id,
          columnName: "date",
          child: OcptPersonSheetDateField(
            label: tr.productionMilestoneDateLabel,
            value: milestone.date,
            isClearable: false,
            onChanged: onDateChanged == null
                ? null
                : (date) {
                    if (date != null) {
                      onDateChanged(date);
                    }
                  },
          ),
        ),
        Text(
          [
            if (days < 0)
              tr.productionMilestoneElapsed(-days)
            else
              tr.productionMilestoneCountdown(days),
            tr.productionMilestoneProgress(doneCount, taskCount),
          ].join(" · "),
          style: muted,
        ),
        OcptResourcesSheetField(
          ownerId: milestone.id,
          conflictTableName: "milestones",
          conflictColumnName: "description",
          label: tr.productionDescriptionLabel,
          value: description,
          multiline: true,
          onChanged: onDescriptionChanged,
        ),
        if (onTaskCreationRequested != null)
          OutlinedButton.icon(
            onPressed: onTaskCreationRequested,
            icon: const Icon(Icons.add, size: 16),
            label: Text(tr.productionTaskForMilestoneAction),
          ),
        if (onDeletionRequested != null)
          OcptDeleteAction(
            label: tr.productionDeleteMilestoneAction,
            onDeleteRequested: onDeletionRequested,
          ),
      ],
    );
  }
}
