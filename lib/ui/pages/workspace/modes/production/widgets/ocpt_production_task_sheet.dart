// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_assignees.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_milestone_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_sheet_note.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_sheet_section.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_date_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_delete_action.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch_segment.dart';

/// The width under which the two dates are stacked, at a text scale of 1.
const double _ocptDatesStackWidth = 260;

/// The sheet of a task. Every callback is null when the plan may not be written to, and what it
/// would change is then read out.
class OcptProductionTaskSheet extends StatelessWidget {
  /// The task shown.
  final OcptTask task;

  /// The milestones, by date.
  final List<OcptMilestone> milestones;

  /// Every live person of the address book.
  final List<OcptPerson> people;

  /// The day lateness is computed against.
  final DateTime today;

  /// The title to show.
  final String title;

  /// The description to show.
  final String description;

  /// Asks the title to take the focus, see [OcptResourcesSheetField.focusRequest].
  final Object? titleFocusRequest;

  /// Called once the title took the focus.
  final VoidCallback? onTitleFocused;

  /// Called with the title typed.
  final ValueChanged<String>? onTitleChanged;

  /// Called with the description typed.
  final ValueChanged<String>? onDescriptionChanged;

  /// Called with the status picked.
  final ValueChanged<OcptTaskStatus>? onStatusChanged;

  /// Called with the start picked.
  final ValueChanged<DateTime>? onStartChanged;

  /// Called with the deadline picked.
  final ValueChanged<DateTime>? onDeadlineChanged;

  /// Called with the milestone picked, or null for none.
  final ValueChanged<String?>? onMilestoneChanged;

  /// Called with the id of a person to add.
  final ValueChanged<String>? onPersonAssigned;

  /// Called with the id of a person to remove.
  final ValueChanged<String>? onPersonUnassigned;

  /// Called when deleting the task is asked for.
  final VoidCallback? onDeletionRequested;

  /// Class constructor
  const OcptProductionTaskSheet({
    super.key,
    required this.task,
    required this.milestones,
    required this.people,
    required this.today,
    required this.title,
    required this.description,
    required this.titleFocusRequest,
    required this.onTitleFocused,
    required this.onTitleChanged,
    required this.onDescriptionChanged,
    required this.onStatusChanged,
    required this.onStartChanged,
    required this.onDeadlineChanged,
    required this.onMilestoneChanged,
    required this.onPersonAssigned,
    required this.onPersonUnassigned,
    required this.onDeletionRequested,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final onStatusChanged = this.onStatusChanged;
    final onStartChanged = this.onStartChanged;
    final onDeadlineChanged = this.onDeadlineChanged;
    final onDeletionRequested = this.onDeletionRequested;
    final milestone = milestones.where((milestone) => milestone.id == task.milestoneId).firstOrNull;
    final daysLate = ocptTaskDaysLate(task, today);

    final start = OcptConflictFieldTint(
      tableName: "tasks",
      rowId: task.id,
      columnName: "startDate",
      child: OcptPersonSheetDateField(
        label: tr.productionStartDateLabel,
        value: task.startDate,
        isClearable: false,
        onChanged: onStartChanged == null ? null : (date) => _report(date, onStartChanged),
      ),
    );
    final deadline = OcptConflictFieldTint(
      tableName: "tasks",
      rowId: task.id,
      columnName: "deadline",
      child: OcptPersonSheetDateField(
        label: tr.productionDeadlineLabel,
        value: task.deadline,
        isClearable: false,
        onChanged: onDeadlineChanged == null ? null : (date) => _report(date, onDeadlineChanged),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          tr.productionTaskSheetLabel,
          style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        OcptConflictInspectorGroup(
          tableName: "tasks",
          rowId: task.id,
          mode: OcptWorkspaceMode.production,
        ),
        OcptResourcesSheetField(
          ownerId: task.id,
          conflictTableName: "tasks",
          conflictColumnName: "title",
          label: "",
          value: title,
          hintText: tr.productionUnnamedTask,
          textStyle: theme.textTheme.titleMedium,
          onChanged: onTitleChanged,
          focusRequest: titleFocusRequest,
          onFocusRequestTaken: onTitleFocused,
        ),
        if (daysLate > 0)
          OcptProductionSheetNote(message: tr.productionTaskLateNote(daysLate), isError: true),
        if (milestone != null && ocptTaskIsAfterMilestone(task, milestone))
          OcptProductionSheetNote(
            message: tr.productionTaskAfterMilestoneNote(
              ocptDaysBetween(milestone.date, task.deadline),
              ocptProductionDayLabel(
                Localizations.localeOf(context).toString(),
                milestone.date,
                today: today,
              ),
            ),
            isError: false,
          ),
        OcptProductionSheetSection(
          label: null,
          conflictField: (tableName: "tasks", rowId: task.id, columnName: "status"),
          isOutlinedInConflict: true,
          child: onStatusChanged == null
              ? Text(ocptTaskStatusLabel(tr, task.status), style: theme.textTheme.bodySmall)
              : OcptViewSwitch<OcptTaskStatus>(
                  isExpanded: true,
                  segments: [
                    for (final status in OcptTaskStatus.values)
                      OcptViewSwitchSegment(value: status, label: ocptTaskStatusLabel(tr, status)),
                  ],
                  value: task.status,
                  onChanged: onStatusChanged,
                ),
        ),
        LayoutBuilder(
          builder: (context, constraints) =>
              constraints.maxWidth < MediaQuery.textScalerOf(context).scale(_ocptDatesStackWidth)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [start, deadline],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(child: start),
                    Expanded(child: deadline),
                  ],
                ),
        ),
        OcptProductionMilestoneField(
          milestones: milestones,
          milestoneId: task.milestoneId,
          today: today,
          taskId: task.id,
          onChanged: onMilestoneChanged,
        ),
        OcptProductionSheetSection(
          label: tr.productionAssigneesLabel,
          child: OcptProductionAssignees(
            people: people,
            assigneeIds: task.assigneeIds,
            onAssigned: onPersonAssigned,
            onUnassigned: onPersonUnassigned,
          ),
        ),
        OcptResourcesSheetField(
          ownerId: task.id,
          conflictTableName: "tasks",
          conflictColumnName: "description",
          label: tr.productionDescriptionLabel,
          value: description,
          multiline: true,
          onChanged: onDescriptionChanged,
        ),
        if (onDeletionRequested != null)
          OcptDeleteAction(
            label: tr.productionDeleteTaskAction,
            onDeleteRequested: onDeletionRequested,
          ),
      ],
    );
  }

  /// Report [date] to [onChanged] when it is a day, not a cleared field.
  void _report(DateTime? date, ValueChanged<DateTime> onChanged) {
    if (date != null) {
      onChanged(date);
    }
  }
}
