// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_convocation.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_convocations_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_sample.dart';

/// The height of the drawing of the help page on convocations and alerts.
const double _height = 130;

/// The minute of the day the sample person arrives at: a quarter to eight.
const int _arrivalMinute = 465;

/// The minute of the day the sample person leaves at: one o'clock.
const int _departureMinute = 780;

/// The drawing of the help page on convocations and alerts: the card the convocations tab of the
/// right panel draws for a person convoked on a slot, with the hours worked out for them.
class OcptScheduleHelpPeopleDrawing extends StatelessWidget {
  /// Class constructor
  const OcptScheduleHelpPeopleDrawing({super.key});

  /// Build the convocations panel over one person.
  @override
  Widget build(BuildContext context) {
    final person = ocptScheduleHelpPerson(Tr.of(context));

    return SizedBox(
      height: _height,
      child: OcptScheduleConvocationsPanel(
        convocations: const [
          OcptDayConvocation(
            personId: "help-person",
            roleId: null,
            guestPersonId: null,
            guestFreeName: null,
            roleCandidateIds: {},
            hasSlotConvocation: true,
            arrivalMinute: _arrivalMinute,
            patStartMinute: ocptScheduleHelpStartMinute,
            patEndMinute: _departureMinute - 30,
            isPatBand: true,
            departureMinute: _departureMinute,
            slotIds: [ocptScheduleHelpSlotId],
          ),
        ],
        personById: {person.id: person},
        roleById: const {},
        slotById: {ocptScheduleHelpSlotId: ocptScheduleHelpSlot(Tr.of(context))},
      ),
    );
  }
}
