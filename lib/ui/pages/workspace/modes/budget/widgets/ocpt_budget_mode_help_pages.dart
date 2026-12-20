// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_figures_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_new_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_resources_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_tools_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_fixed_text.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// Tell whether the help of the budget mode may open by itself: not under a read-only preview
/// ([isReadOnly]), and not when the mode was reached by a request to reveal an object
/// ([hasRevealRequest]), which has a place to go to. A budget just created is the very case it is
/// for, so it does not prevent it.
bool ocptBudgetCanOpenModeHelp({required bool isReadOnly, required bool hasRevealRequest}) =>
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

/// Make the four pages of the help of the budget mode: the new button, the three figures of a
/// poste, what pays for the film, and the tools.
///
/// [context] is the context of the dialog: the width read from it, the window's, tells whether the
/// mode is laid out compactly, where the new button is a round one at the bottom of the screen.
List<OcptModeHelpPage> ocptBudgetModeHelpPagesOf(BuildContext context) {
  final tr = Tr.of(context);
  final isCompact = ocptIsCompactWidth(MediaQuery.sizeOf(context).width);

  return [
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptBudgetModeHelpNewDrawing()),
      title: tr.budgetModeHelpNewTitle(tr.budgetHeaderNewAction),
      body: isCompact
          ? tr.budgetModeHelpNewCompactBody(
              tr.budgetHeaderExpensesSegmentLabel,
              tr.budgetNewShowAllGesturesAction,
            )
          : tr.budgetModeHelpNewBody(
              tr.budgetHeaderNewAction,
              tr.budgetHeaderExpensesSegmentLabel,
              tr.budgetNewShowAllGesturesAction,
            ),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptBudgetModeHelpFiguresDrawing()),
      title: tr.budgetModeHelpFiguresTitle,
      body: tr.budgetModeHelpFiguresBody(tr.budgetHeaderExpensesSegmentLabel),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptBudgetModeHelpResourcesDrawing()),
      title: tr.budgetModeHelpResourcesTitle,
      body: tr.budgetModeHelpResourcesBody(tr.budgetHeaderResourcesSegmentLabel),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptBudgetModeHelpToolsDrawing()),
      title: tr.budgetModeHelpToolsTitle,
      body: tr.budgetModeHelpToolsBody(
        tr.budgetHeaderToolsSegmentLabel,
        tr.budgetHeaderCashFlowSegmentLabel,
        tr.budgetHeaderLogisticsSegmentLabel,
        tr.budgetHeaderSharingSegmentLabel,
      ),
    ),
  ];
}
