// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_help_board_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_help_plan_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_help_timeline_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_framed.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// Tell whether the help of the production mode may open by itself: not under a read-only preview
/// ([isReadOnly]), and not when the mode was reached by a request to reveal an object
/// ([hasRevealRequest]), which has a place to go to. An empty plan is the very case it is for, so
/// it does not prevent it.
bool ocptProductionCanOpenHelp({required bool isReadOnly, required bool hasRevealRequest}) =>
    !isReadOnly && !hasRevealRequest;

/// Tell whether the help is worded for a finger: the gestures of the mode follow the device that
/// points, which a phone or a tablet has no other than.
bool ocptProductionHelpIsTouch(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => true,
  TargetPlatform.linux || TargetPlatform.windows || TargetPlatform.macOS => false,
};

/// Get the sentences on milestones and tasks, worded for the width of the window of [context].
String ocptProductionPlanHelpBody(BuildContext context) {
  final tr = Tr.of(context);
  final width = MediaQuery.sizeOf(context).width;
  final adding = ocptIsPhoneWidth(width)
      ? tr.productionHelpPlanNewPhone
      : (ocptIsCompactWidth(width)
            ? tr.productionHelpPlanNewCompact
            : tr.productionHelpPlanNewWide(tr.productionNewAction));

  return "${tr.productionHelpPlanBody} $adding";
}

/// Get the sentences on the timeline, its gestures worded for the device of [context].
String ocptProductionTimelineHelpBody(BuildContext context) {
  final tr = Tr.of(context);
  final gestures = ocptProductionHelpIsTouch(context)
      ? tr.productionHelpTimelineTouch
      : tr.productionHelpTimelineMouse;
  final shown = tr.productionHelpTimelineBody(
    tr.productionZoomWeeks,
    tr.productionZoomMonths,
    tr.productionTodayAction,
  );

  return "$shown $gestures";
}

/// Get the sentences on the board, worded for the device and the width of the window of [context].
String ocptProductionBoardHelpBody(BuildContext context) {
  final tr = Tr.of(context);
  final gestures = ocptProductionHelpIsTouch(context)
      ? tr.productionHelpBoardTouch
      : tr.productionHelpBoardMouse;

  return [
    tr.productionHelpBoardBody(tr.productionViewBoard),
    gestures,
    if (ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)) tr.productionHelpBoardSwipe,
  ].join(" ");
}

/// Get the sentence on the exports, worded for where the width of the window of [context] puts
/// their control.
String ocptProductionExportHelpBody(BuildContext context) {
  final tr = Tr.of(context);

  return ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)
      ? tr.productionHelpExportPhoneBody(tr.workspaceExportAction)
      : tr.productionHelpExportBody(tr.workspaceExportAction);
}

/// Make the three pages of the help of the production mode: milestones and tasks, the timeline, and
/// the board with the exports.
///
/// [context] is the context of the dialog: the width read from it, the window's, and its platform
/// word the gestures and the controls.
List<OcptModeHelpPage> ocptProductionHelpPagesOf(BuildContext context) {
  final tr = Tr.of(context);

  return [
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptProductionHelpPlanDrawing()),
      title: tr.productionHelpPlanTitle,
      body: ocptProductionPlanHelpBody(context),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptProductionHelpTimelineDrawing()),
      title: tr.productionHelpTimelineTitle,
      body: ocptProductionTimelineHelpBody(context),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptProductionHelpBoardDrawing()),
      title: tr.productionHelpBoardTitle,
      body: "${ocptProductionBoardHelpBody(context)} ${ocptProductionExportHelpBody(context)}",
    ),
  ];
}
