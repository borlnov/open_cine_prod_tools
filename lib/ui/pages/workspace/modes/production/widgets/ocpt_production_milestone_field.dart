// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_sheet_section.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The value of the entry standing for no milestone, distinct from every id.
const String _ocptNoMilestone = "";

/// The milestone a task is done before: a drop-down over the milestones by date, or the name alone
/// when it may not be changed.
class OcptProductionMilestoneField extends StatelessWidget {
  /// The milestones, by date.
  final List<OcptMilestone> milestones;

  /// The id of the milestone of the task, or null for none.
  final String? milestoneId;

  /// The calendar day it is, a day of another year being written with its year.
  final DateTime today;

  /// The id of the task, which a conflict about its milestone names.
  final String taskId;

  /// Called with the id picked, null for none; null itself withholds the drop-down.
  final ValueChanged<String?>? onChanged;

  /// Class constructor
  const OcptProductionMilestoneField({
    super.key,
    required this.milestones,
    required this.milestoneId,
    required this.today,
    required this.taskId,
    required this.onChanged,
  });

  /// Build the field as an [OcptProductionSheetSection].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final onChanged = this.onChanged;
    final locale = Localizations.localeOf(context).toString();
    final entries = <String, String>{
      _ocptNoMilestone: tr.productionNoMilestoneGroup,
      for (final milestone in milestones)
        milestone.id: tr.productionMilestoneChoice(
          ocptMilestoneNameLabel(tr, milestone),
          ocptProductionDayLabel(locale, milestone.date, today: today),
        ),
    };
    final value = entries.containsKey(milestoneId) ? milestoneId! : _ocptNoMilestone;

    return OcptProductionSheetSection(
      label: tr.productionMilestoneSheetLabel,
      conflictField: (tableName: "tasks", rowId: taskId, columnName: "milestoneId"),
      isOutlinedInConflict: onChanged == null,
      child: onChanged == null
          ? Text(entries[value]!, style: theme.textTheme.bodySmall)
          : InputDecorator(
              decoration: const InputDecoration(isDense: true),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  isDense: true,
                  value: value,
                  style: theme.textTheme.bodySmall,
                  items: [
                    for (final entry in entries.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (picked) {
                    if (picked != null && picked != value) {
                      onChanged(picked == _ocptNoMilestone ? null : picked);
                    }
                  },
                ),
              ),
            ),
    );
  }
}
