// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_resources_coverage.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financing_metrics.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_budget_labels.dart';

/// The width of the band, inside its padding, under which its parts are stacked instead of laid
/// out in a row: the figure, the button and their gaps need about this much before the bar has any
/// room.
const double _ocptStackedBelowWidth = 560;

/// The coverage band, under everything: `Le film coûte` and the quote's own total on the left, a
/// two-tone bar and a sentence in the middle, and an action back to the expenses document on the
/// right. Where the room is short (a phone, a narrow window) the three are stacked.
///
/// **Draws only while [OcptBudgetResourcesCoverage.needs] holds something** — `OcptBudgetFinancing`
/// itself withholds this widget entirely while the quote is empty, the same reading the cash
/// projection card already follows.
class OcptBudgetFinancingCoverageBand extends StatelessWidget {
  /// What the band reads — never computed here, always `ocptBudgetResourcesCoverageOf`'s own
  /// answer.
  final OcptBudgetResourcesCoverage coverage;

  /// The project's currency, an ISO 4217 code.
  final String currencyCode;

  /// Called when the band's own action is clicked.
  final VoidCallback onExpensesRequested;

  /// Class constructor
  const OcptBudgetFinancingCoverageBand({
    super.key,
    required this.coverage,
    required this.currencyCode,
    required this.onExpensesRequested,
  });

  /// Build the budget financing coverage band as a [Card].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final needs = coverage.needs;
    final needsAmount = ocptBudgetAmountLabel(needs.amountCents, currencyCode);
    final needsText = needs.isComplete
        ? needsAmount
        : tr.budgetDashboardBalanceCoverageReadOut(
            needsAmount,
            needs.coveredLineCount,
            needs.lineCount,
          );

    final receivedFraction = needs.amountCents <= 0
        ? (coverage.received.amountCents > 0 ? 1.0 : 0.0)
        : (coverage.received.amountCents / needs.amountCents).clamp(0.0, 1.0);
    final plannedFraction = needs.amountCents <= 0
        ? (coverage.plannedCents > 0 ? 1.0 : 0.0)
        : (coverage.plannedCents / needs.amountCents).clamp(0.0, 1.0);

    final receivedAmount = ocptBudgetAmountLabel(coverage.received.amountCents, currencyCode);
    final promisedAmount = ocptBudgetAmountLabel(coverage.promisedCents, currencyCode);
    final suffixColor = coverage.isCovered
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.error;
    final suffixText = coverage.isCovered
        ? tr.budgetFinancingCoverageCoveredReadOut
        : tr.budgetFinancingCoverageMissingReadOut(
            ocptBudgetAmountLabel(coverage.missingCents, currencyCode),
          );

    final needsBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          tr.budgetFinancingCoverageTitle.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        Text(needsText, style: theme.textTheme.titleMedium),
      ],
    );

    final gaugeBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(ocptBudgetFinancingCoverageBarHeight / 2),
              child: SizedBox(
                height: ocptBudgetFinancingCoverageBarHeight,
                child: ColoredBox(color: theme.colorScheme.surfaceContainerHigh),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(ocptBudgetFinancingCoverageBarHeight / 2),
              child: FractionallySizedBox(
                widthFactor: plannedFraction,
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  height: ocptBudgetFinancingCoverageBarHeight,
                  child: ColoredBox(color: theme.colorScheme.primary.withValues(alpha: 0.35)),
                ),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(ocptBudgetFinancingCoverageBarHeight / 2),
              child: FractionallySizedBox(
                widthFactor: receivedFraction,
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  height: ocptBudgetFinancingCoverageBarHeight,
                  child: ColoredBox(color: theme.colorScheme.primary),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            style: theme.textTheme.bodySmall,
            children: [
              TextSpan(text: tr.budgetFinancingCoverageReadOut(receivedAmount, promisedAmount)),
              const TextSpan(text: " · "),
              TextSpan(
                text: suffixText,
                style: TextStyle(
                  color: suffixColor,
                  fontWeight: coverage.isCovered ? null : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final expensesButton = OutlinedButton(
      onPressed: onExpensesRequested,
      child: Text(tr.budgetFinancingCoverageExpensesAction),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        // The row has fixed parts (the figure, the button) that leave the bar no width on a narrow
        // window: there the three parts are stacked, the button on its own line, at its start, since
        // the floating button of a narrow window sits at the end of the screen.
        child: LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth < _ocptStackedBelowWidth
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    needsBlock,
                    const SizedBox(height: 12),
                    gaugeBlock,
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerLeft, child: expensesButton),
                  ],
                )
              : Row(
                  children: [
                    SizedBox(width: ocptBudgetFinancingCoverageNeedsColumnWidth, child: needsBlock),
                    const SizedBox(width: 24),
                    Expanded(child: gaugeBlock),
                    const SizedBox(width: 24),
                    expensesButton,
                  ],
                ),
        ),
      ),
    );
  }
}
