// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_detail_stepper.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financing_coverage_band.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_sample.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_scaled.dart';

/// The drawing of the third page of the budget help: the gauge of the resources against the quote,
/// over the two states of a resource.
class OcptBudgetModeHelpResourcesDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBudgetModeHelpResourcesDrawing({super.key});

  /// Build the gauge over the stepper, as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    final band = OcptBudgetFinancingCoverageBand(
      coverage: ocptBudgetModeHelpCoverage,
      currencyCode: ocptBudgetModeHelpCurrency,
      onExpensesRequested: () {},
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // As the screen draws it: one row where the layout is wide, laid out at its own width and
        // shrunk to the room, and stacked where the layout is compact.
        if (ocptIsCompactWidth(MediaQuery.sizeOf(context).width))
          band
        else
          OcptBudgetModeHelpScaled(width: 600, child: band),
        const SizedBox(height: 12),
        OcptBudgetDetailStepper(
          stepLabels: [tr.budgetDetailStepPromisedLabel, tr.budgetFinancingColumnReceived],
          reachedCount: 1,
        ),
      ],
    );
  }
}
