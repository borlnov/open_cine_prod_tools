// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_tax_basis.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_cost_tracking_account_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_sample.dart';

/// The drawing of the second page of the budget help: a poste picked in the expenses, with what is
/// committed and paid against its quote.
class OcptBudgetModeHelpFiguresDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBudgetModeHelpFiguresDrawing({super.key});

  /// Build the card of the poste.
  @override
  Widget build(BuildContext context) => OcptBudgetCostTrackingAccountCard(
    account: ocptBudgetModeHelpAccount(Tr.of(context)),
    isSimplified: true,
    isSelected: true,
    taxBasis: OcptBudgetTaxBasis.includingTax,
    defaultVatRateBasisPoints: null,
    currencyCode: ocptBudgetModeHelpCurrency,
    paidCents: ocptBudgetModeHelpPaidCents,
    committedCents: ocptBudgetModeHelpCommittedCents,
    inKindCoveredCents: 0,
    onTap: () {},
  );
}
