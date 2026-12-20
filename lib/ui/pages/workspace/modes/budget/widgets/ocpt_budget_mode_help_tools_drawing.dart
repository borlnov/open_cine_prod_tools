// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_tax_basis.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_tools_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_scaled.dart';

/// The width the header is laid out at: the room its three rows of switches need.
const double _ocptToolsDrawingWidth = 440;

/// The drawing of the fourth page of the budget help: the header of the mode on its Tools view,
/// with the three pages the view holds. Its controls wrap to the width it is laid out at.
class OcptBudgetModeHelpToolsDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBudgetModeHelpToolsDrawing({super.key});

  /// Build the header on its Tools view, with its new button where the layout is wide.
  @override
  Widget build(BuildContext context) {
    final isCompact = ocptIsCompactWidth(MediaQuery.sizeOf(context).width);

    return OcptBudgetModeHelpScaled(
      width: _ocptToolsDrawingWidth,
      child: OcptBudgetHeader(
        view: OcptBudgetView.tools,
        onViewSelected: (_) {},
        toolsView: OcptBudgetToolsView.cashFlow,
        onToolsViewSelected: (_) {},
        isSimplified: true,
        onSimplifiedChanged: (_) {},
        taxBasis: OcptBudgetTaxBasis.includingTax,
        onTaxBasisChanged: (_) {},
        accounts: const [],
        filterAccountId: null,
        onAccountFilterCleared: () {},
        alertCount: 0,
        captureLabel: isCompact ? null : Tr.of(context).budgetHeaderNewAction,
        onCaptureRequested: isCompact ? null : () {},
      ),
    );
  }
}
