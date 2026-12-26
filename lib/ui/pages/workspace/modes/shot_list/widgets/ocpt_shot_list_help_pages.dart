// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_help_add_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_help_coverage_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_help_row_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_help_views_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_framed.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// Tell whether the help of the shot list mode may open by itself: not under a read-only preview
/// ([isReadOnly]), only when the screenplay has a sequence ([hasSequence]), since without one the
/// screen shows nothing of what the pages talk about, and not when the mode was reached to bring
/// something into view ([hasRevealRequest]), which has a place to go to. The help is then left for
/// the next opening of the mode, and stays reachable from the menu.
bool ocptShotListCanOpenHelp({
  required bool isReadOnly,
  required bool hasSequence,
  required bool hasRevealRequest,
}) => !isReadOnly && hasSequence && !hasRevealRequest;

/// Make the four pages of the help of the shot list mode: adding a shot, opening it, covering the
/// screenplay text, and the board and the floor plans.
///
/// [context] is the context of the dialog, whose width is the one of the window: it says whether
/// the mode is laid out compactly, where the add button floats over the table and the board and the
/// floor plans are only read.
List<OcptModeHelpPage> ocptShotListHelpPagesOf(BuildContext context) {
  final tr = Tr.of(context);
  final isCompact = ocptIsCompactWidth(MediaQuery.sizeOf(context).width);

  return [
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptShotListHelpAddDrawing()),
      title: tr.shotListHelpAddTitle,
      body: isCompact
          ? tr.shotListHelpAddCompactBody(
              tr.shotListAddAction,
              tr.shotListAddShotMenuItem,
              tr.shotListAddSoundOnlyMenuItem,
            )
          : tr.shotListHelpAddBody(
              tr.shotListAddAction,
              tr.shotListAddShotMenuItem,
              tr.shotListAddSoundOnlyMenuItem,
            ),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptShotListHelpRowDrawing()),
      title: tr.shotListHelpOpenTitle,
      body: tr.shotListHelpOpenBody,
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptShotListHelpCoverageDrawing()),
      title: tr.shotListHelpCoverTitle,
      body: tr.shotListHelpCoverBody(
        tr.shotListInspectorCoverageSectionTitle,
        tr.shotListCoverageSelectAction,
      ),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptShotListHelpViewsDrawing()),
      title: tr.shotListHelpViewsTitle,
      body: isCompact
          ? tr.shotListHelpViewsCompactBody(
              tr.shotListBoardBoardSegmentLabel,
              tr.shotListFloorPlanSegmentLabel,
            )
          : tr.shotListHelpViewsBody(
              tr.shotListBoardBoardSegmentLabel,
              tr.shotListFloorPlanSegmentLabel,
            ),
    ),
  ];
}
