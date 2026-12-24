// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_element_return.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// Get what follows the name of the camera body [body] at [now], with the colour it is painted in,
/// or null when nothing is to be said: that it was returned, that it goes back today (with its
/// hour when it has one), or that its return is overdue.
({String text, Color color})? ocptOnSetCameraBodyMarkOf(
  BuildContext context,
  OcptElement body,
  DateTime now,
) {
  final tr = Tr.of(context);
  if (body.isReturned) {
    return (text: tr.onSetStripBodyReturned, color: ocptWarningColor(context));
  }

  final minute = body.returnMinute;

  return switch (ocptElementReturnStateOf(body, now)) {
    OcptElementReturnState.none || OcptElementReturnState.later => null,
    OcptElementReturnState.today => (
      text: minute == null
          ? tr.onSetStripBodyReturnToday
          : tr.onSetStripBodyReturnAt(ocptFormatDayMinute(minute)),
      color: ocptWarningColor(context),
    ),
    OcptElementReturnState.overdue => (
      text: tr.onSetStripBodyReturnOverdue,
      color: Theme.of(context).colorScheme.error,
    ),
  };
}
