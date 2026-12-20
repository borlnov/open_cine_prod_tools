// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_tax_basis.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_cost_tracking_account_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_detail_stepper.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_sample.dart';

/// The drawing of the second page of the budget help: a poste picked in the expenses, with what is
/// committed and paid against its quote, over the three states of a spend.
class OcptBudgetModeHelpFiguresDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBudgetModeHelpFiguresDrawing({super.key});

  /// Build the card of the poste over the stepper, as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OcptBudgetCostTrackingAccountCard(
          account: ocptBudgetModeHelpAccount(tr),
          isSimplified: true,
          isSelected: true,
          taxBasis: OcptBudgetTaxBasis.includingTax,
          defaultVatRateBasisPoints: null,
          currencyCode: ocptBudgetModeHelpCurrency,
          paidCents: ocptBudgetModeHelpPaidCents,
          committedCents: ocptBudgetModeHelpCommittedCents,
          inKindCoveredCents: 0,
          onTap: () {},
        ),
        const SizedBox(height: 12),
        OcptBudgetDetailStepper(
          stepLabels: [
            tr.budgetDetailStepEstimatedLabel,
            tr.budgetInspectorFigureCommitted,
            tr.budgetInspectorFigurePaid,
          ],
          reachedCount: 3,
        ),
      ],
    );
  }
}
