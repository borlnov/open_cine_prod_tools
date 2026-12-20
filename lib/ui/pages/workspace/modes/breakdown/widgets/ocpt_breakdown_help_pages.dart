// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_legend_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_link_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_mark_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_sheet_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_framed.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_breakdown_labels.dart';

/// Tell whether the help of the breakdown mode may open by itself: not under a read-only preview
/// ([isReadOnly]), only when the screenplay has a scene ([hasScene]), since without one the screen
/// shows nothing of what the pages talk about, and not when the mode was reached to bring
/// something into view ([hasRevealRequest]), which has a place to go to. The help is then left for
/// the next opening of the mode, and stays reachable from the menu.
bool ocptBreakdownCanOpenHelp({
  required bool isReadOnly,
  required bool hasScene,
  required bool hasRevealRequest,
}) => !isReadOnly && hasScene && !hasRevealRequest;

/// Make the four pages of the help of the breakdown mode: tagging a passage, linking or creating
/// an element, the scene sheet, and the legend with the recap.
///
/// [context] is the context of the dialog, whose width is the one of the window: it says whether
/// the mode is laid out compactly, where the scene list and its legend are in a left panel closed
/// at first.
List<OcptModeHelpPage> ocptBreakdownHelpPagesOf(BuildContext context) {
  final tr = Tr.of(context);
  final isCompact = ocptIsCompactWidth(MediaQuery.sizeOf(context).width);

  return [
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptBreakdownHelpMarkDrawing()),
      title: tr.breakdownHelpMarkTitle,
      body: tr.breakdownHelpMarkBody,
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptBreakdownHelpLinkDrawing()),
      title: tr.breakdownHelpLinkTitle,
      body: tr.breakdownHelpLinkBody(tr.breakdownPopoverCreateElementTitle),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptBreakdownHelpSheetDrawing()),
      title: tr.breakdownHelpSheetTitle,
      body: tr.breakdownHelpSheetBody(
        ocptBreakdownSceneStatusLabel(tr, OcptBreakdownSceneStatus.toDo),
        ocptBreakdownSceneStatusLabel(tr, OcptBreakdownSceneStatus.inProgress),
        ocptBreakdownSceneStatusLabel(tr, OcptBreakdownSceneStatus.done),
      ),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptBreakdownHelpLegendDrawing()),
      title: tr.breakdownHelpLegendTitle,
      body: isCompact
          ? tr.breakdownHelpLegendCompactBody(
              tr.breakdownLegendTitle,
              tr.breakdownHeaderRecapSegmentLabel,
            )
          : tr.breakdownHelpLegendBody(
              tr.breakdownLegendTitle,
              tr.breakdownHeaderRecapSegmentLabel,
            ),
    ),
  ];
}
