// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_days_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_people_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_place_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_times_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_fixed_text.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';

/// Tell whether the help of the schedule mode may open by itself: not under a read-only preview
/// ([isReadOnly]), and not when the mode was reached by a request to reveal an object
/// ([hasRevealRequest]), which has a place to go to. A project with no shooting day is the very
/// case it is for, so it does not prevent it.
bool ocptScheduleCanOpenHelp({required bool isReadOnly, required bool hasRevealRequest}) =>
    !isReadOnly && !hasRevealRequest;

/// The drawing of a page: [child] at a fixed text size, away from the frame's edges.
class _Framed extends StatelessWidget {
  /// The drawing.
  final Widget child;

  /// Class constructor
  const _Framed({required this.child});

  /// Build the drawing under a text scaler that does not scale, with an inner margin.
  @override
  Widget build(BuildContext context) => OcptModeHelpFixedText(
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: child),
  );
}

/// Make the four pages of the help of the schedule mode: a day and its slots, placing shots, the
/// computed times, and the convocations and alerts.
///
/// [context] is the context of the dialog: the width read from it, the window's, tells whether the
/// mode is laid out compactly, where the days list is in a panel closed at first.
List<OcptModeHelpPage> ocptScheduleHelpPagesOf(BuildContext context) {
  final tr = Tr.of(context);
  final isCompact = ocptIsCompactWidth(MediaQuery.sizeOf(context).width);

  return [
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptScheduleHelpDaysDrawing()),
      title: tr.scheduleHelpDaysTitle,
      body: isCompact
          ? tr.scheduleHelpDaysCompactBody(tr.scheduleNewDayAction, tr.scheduleAddSlotAction)
          : tr.scheduleHelpDaysBody(tr.scheduleNewDayAction, tr.scheduleAddSlotAction),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptScheduleHelpPlaceDrawing()),
      title: tr.scheduleHelpPlaceTitle,
      body: tr.scheduleHelpPlaceBody(
        tr.scheduleAddBlockAction,
        ocptShootingBlockKindLabel(tr, OcptShootingBlockKind.shot),
        tr.scheduleUnplacedPanelTitle,
      ),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptScheduleHelpTimesDrawing()),
      title: tr.scheduleHelpTimesTitle,
      body: tr.scheduleHelpTimesBody(
        tr.scheduleSlotAnchorStartFixed,
        tr.scheduleSlotAnchorEndFixed,
      ),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptScheduleHelpPeopleDrawing()),
      title: tr.scheduleHelpPeopleTitle,
      body: tr.scheduleHelpPeopleBody(
        tr.scheduleSlotPeopleSectionTitle,
        tr.scheduleRightDockConvocationsTabLabel,
        tr.scheduleRightDockAlertsTabLabel,
      ),
    ),
  ];
}
