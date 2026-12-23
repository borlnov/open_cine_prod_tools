// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_report_days_choice.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_schedule_day_selection_list.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';

/// The days part of the script supervisor's report options: three single choices, and the list
/// of days when they are picked.
class OcptOnSetReportDaysChoice extends StatelessWidget {
  /// The choice made.
  final OcptReportDaysChoice choice;

  /// The day the mode follows, or null when it cannot be offered.
  final OcptShootingDay? followedDay;

  /// The live days that hold a take, offered when the days are picked.
  final List<OcptShootingDay> days;

  /// The ids of the days ticked in the list.
  final Set<String> pickedDayIds;

  /// Called with the choice the user made.
  final ValueChanged<OcptReportDaysChoice> onChoiceChanged;

  /// Called with the full next set of ticked day ids.
  final ValueChanged<Set<String>> onPickedChanged;

  /// Class constructor
  const OcptOnSetReportDaysChoice({
    required this.choice,
    required this.followedDay,
    required this.days,
    required this.pickedDayIds,
    required this.onChoiceChanged,
    required this.onPickedChanged,
    super.key,
  });

  /// Build the choices as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final followedDay = this.followedDay;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RadioGroup<OcptReportDaysChoice>(
          groupValue: choice,
          onChanged: (next) {
            if (next != null) {
              onChoiceChanged(next);
            }
          },
          child: Column(
            children: [
              if (followedDay != null)
                RadioListTile<OcptReportDaysChoice>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  mouseCursor: ocpt_theme.ocptClickableCursor,
                  value: OcptReportDaysChoice.followed,
                  title: Text(
                    tr.scriptReportDaysDay(ocptScheduleDayTagLabel(tr, followedDay.dayNumber)),
                  ),
                ),
              RadioListTile<OcptReportDaysChoice>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                mouseCursor: ocpt_theme.ocptClickableCursor,
                value: OcptReportDaysChoice.all,
                title: Text(tr.scriptReportDaysAll),
              ),
              RadioListTile<OcptReportDaysChoice>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                mouseCursor: ocpt_theme.ocptClickableCursor,
                value: OcptReportDaysChoice.picked,
                title: Text(tr.scriptReportDaysPick),
              ),
            ],
          ),
        ),
        if (choice == OcptReportDaysChoice.picked)
          OcptScheduleDaySelectionList(
            days: days,
            selectedDayIds: pickedDayIds,
            onChanged: onPickedChanged,
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}
