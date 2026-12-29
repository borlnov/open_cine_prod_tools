// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_tools_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_view.dart';

/// The right dock's own `Help` tab: the mode's explanation of itself, contextual to whichever
/// route is currently on screen.
///
/// It answers a real defect rather than a missing feature — a production that had used the mode
/// still could not say what told several of the old sibling pages apart. That defect used to be
/// answered by a two-by-two matrix crossing what is only promised against what has actually moved;
/// the matrix answered a navigation of sibling pages that no longer exists. What a route's own
/// rows actually do is pass through a small **chain of states** — an estimate becomes a
/// commitment becomes a payment, a promise becomes a receipt — so every route but the tools
/// drawer's own `Logistics` page now opens on that chain ([_OcptBudgetHelpChain]) instead: one cell
/// per state, left to right, each carrying the state's own word and, under it, a short caption
/// naming where that figure comes from. `Logistics` draws no chain — it is not a stage of anything,
/// and its own first paragraph says so. Under the chain, one sentence says how a step
/// becomes the next; the page below it is the detail. **This widget writes nothing** — like
/// `OcptBudgetLogistics` (`docs/architecture/budget.md`), it carries no `isReadOnly` flag at all,
/// and is offered identically under a previewed version.
///
/// **Its first control is the button that opens the help pages of the whole mode** (the four pages
/// that open by themselves the first time): this tab is where the mode asks for them again, since
/// the mode adds no entry of its own to the `⋮` menu, where the other modes put theirs. The button
/// is offered under a previewed version too, the pages only reading, and is left out where
/// [onModeHelpRequested] is null.
///
/// **[view] and [toolsView] together answer every question this file asks**, the mode's six routes
/// being a chip and, under `Tools`, one of the drawer's own three pages. Each route's own strings
/// are keyed on the route rather than on the widget drawing it — `budgetHelpExpenses…`,
/// `budgetHelpCashFlow…`, `budgetHelpResources…` — so the ARB reads in the same words the chips do,
/// and a paragraph inserted into a route's own reading order renumbers that route's keys rather
/// than being appended out of place.
class OcptBudgetHelp extends StatelessWidget {
  /// Which of the mode's four chips the help follows.
  final OcptBudgetView view;

  /// Which of the tools drawer's own three pages the help follows, while [view] is
  /// [OcptBudgetView.tools] — read even while it is not, but then ignored by every switch below.
  final OcptBudgetToolsView toolsView;

  /// Called when the reader asks for the help pages of the whole mode, or null to offer no such
  /// button. The button is never withheld under a previewed version, since the pages only read.
  final VoidCallback? onModeHelpRequested;

  /// Class constructor
  const OcptBudgetHelp({
    super.key,
    required this.view,
    required this.toolsView,
    this.onModeHelpRequested,
  });

  /// Build the budget help as a [SingleChildScrollView].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final steps = _chainStepsOf(tr);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onModeHelpRequested != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key("ocptBudgetHelpModeHelpButton"),
                onPressed: onModeHelpRequested,
                icon: const Icon(Icons.help_outline, size: 16),
                label: Text(tr.modeHelpMenuEntry),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (steps.isNotEmpty) ...[
            _OcptBudgetHelpChain(
              steps: steps,
              highlightedIndex: _highlightedStepIndexOf(),
              currentStepBadge: tr.budgetHelpChainCurrentStepBadge,
            ),
            const SizedBox(height: 8),
            Text(
              _chainSentenceOf(tr)!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 20),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 16),
          ],
          Text(_titleOf(tr), style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            _subtitleOf(tr),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          for (final paragraph in _bodyOf(tr)) ...[
            Text(paragraph, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  /// Get the chain [_OcptBudgetHelpChain] draws for the current route, or empty on `tools › regie`
  /// —
  /// see the class doc comment for why logistics draws none.
  ///
  /// `tools › cashFlow` reads the very same chain as `expenses`: it is that document's own middle
  /// state, seen on its own page, never a chain of its own. **[OcptBudgetView.dashboard] reads it
  /// too, for the same reason**: its KPI tiles are that very chain's own figures, read at the
  /// whole-project level rather than account by account, so the chain that explains them is the
  /// very one that already explains the other two.
  List<(String label, String caption)> _chainStepsOf(Tr tr) => switch ((view, toolsView)) {
    (OcptBudgetView.tools, OcptBudgetToolsView.logistics) => const [],
    (OcptBudgetView.dashboard, _) || (OcptBudgetView.expenses, _) => _expensesChainSteps(tr),
    (OcptBudgetView.tools, OcptBudgetToolsView.cashFlow) => _expensesChainSteps(tr),
    (OcptBudgetView.resources, _) => _resourcesChainSteps(tr),
    (OcptBudgetView.tools, OcptBudgetToolsView.sharing) => _sharingChainSteps(tr),
  };

  /// Get the expenses chain: a quote line, resolved as [Tr.budgetDetailStepEstimatedLabel] — the
  /// very
  /// word the detail panel's own stepper already shows for it — becomes a commitment
  /// ([Tr.budgetInspectorFigureCommitted]), settled by an entry ([Tr.budgetInspectorFigurePaid]).
  List<(String, String)> _expensesChainSteps(Tr tr) => [
    (tr.budgetDetailStepEstimatedLabel, tr.budgetHelpChainExpensesEstimatedCaption),
    (tr.budgetInspectorFigureCommitted, tr.budgetHelpChainExpensesCommittedCaption),
    (tr.budgetInspectorFigurePaid, tr.budgetHelpChainExpensesPaidCaption),
  ];

  /// Get [OcptBudgetView.resources]' own chain: a resource or a taking is promised
  /// ([Tr.budgetDetailStepPromisedLabel]), and becomes received
  /// ([Tr.budgetFinancingColumnReceived]) the moment a journal entry names it — no hand-typed step
  /// in between, unlike the expenses chain's own commitment.
  List<(String, String)> _resourcesChainSteps(Tr tr) => [
    (tr.budgetDetailStepPromisedLabel, tr.budgetHelpChainResourcesPromisedCaption),
    (tr.budgetFinancingColumnReceived, tr.budgetHelpChainResourcesReceivedCaption),
  ];

  /// Get `tools › sharing`'s own chain: the takings received ([Tr.budgetFinancingColumnReceived] —
  /// read
  /// from [OcptBudgetView.resources], not typed here) become what has already been repaid
  /// ([Tr.budgetSharingRepaidLabel]) and what is left to share
  /// ([Tr.budgetSharingLeftToShareLabel]).
  List<(String, String)> _sharingChainSteps(Tr tr) => [
    (tr.budgetFinancingColumnReceived, tr.budgetHelpChainSharingReceivedCaption),
    (tr.budgetSharingRepaidLabel, tr.budgetHelpChainSharingRepaidCaption),
    (tr.budgetSharingLeftToShareLabel, tr.budgetHelpChainSharingLeftToShareCaption),
  ];

  /// Get the sentence printed under the chain, or null on `tools › regie` where [_chainStepsOf] is
  /// already empty and nothing is printed at all.
  String? _chainSentenceOf(Tr tr) => switch ((view, toolsView)) {
    (OcptBudgetView.tools, OcptBudgetToolsView.logistics) => null,
    (OcptBudgetView.dashboard, _) ||
    (OcptBudgetView.expenses, _) => tr.budgetHelpChainExpensesSentence,
    (OcptBudgetView.tools, OcptBudgetToolsView.cashFlow) => tr.budgetHelpChainExpensesSentence,
    (OcptBudgetView.resources, _) => tr.budgetHelpChainResourcesSentence,
    (OcptBudgetView.tools, OcptBudgetToolsView.sharing) => tr.budgetHelpChainSharingSentence,
  };

  /// Tell which of [_chainStepsOf]'s own steps is the current route's own — "you are here" — or
  /// null
  /// where none stands for it in particular.
  ///
  /// **`expenses` and [OcptBudgetView.resources] both highlight nothing.** Each reads every one of
  /// its own columns at once — the cost report an account's estimate, commitment and payment side
  /// by side, the resources tree a row's promise and its receipt side by side — so no single step
  /// of the chain is the one it stands in, unlike `tools › cashFlow` (a payment, the chain's own
  /// `Paid` step). Saying so a second time under the chain would only restate what "nothing
  /// highlighted" already says; the sentence there is left to state how a step becomes the next
  /// instead, exactly as every other route's does. `tools › sharing` highlights nothing for the
  /// same reason: it reads its three states together, in one card and one table, rather than
  /// opening on one of them. [OcptBudgetView.dashboard] highlights nothing for the very same
  /// reason as `expenses`: its KPI tiles read the quoted, paid and committed figures side by side,
  /// not one step of the chain in particular.
  int? _highlightedStepIndexOf() => switch ((view, toolsView)) {
    (OcptBudgetView.tools, OcptBudgetToolsView.cashFlow) => 2,
    (OcptBudgetView.dashboard, _) ||
    (OcptBudgetView.expenses, _) ||
    (OcptBudgetView.resources, _) ||
    (OcptBudgetView.tools, OcptBudgetToolsView.logistics) ||
    (OcptBudgetView.tools, OcptBudgetToolsView.sharing) => null,
  };

  /// Get the current route's own heading — the very word its band shows above the centre, so the
  /// reader finds the same name here as on screen (`OcptBudgetHeader._titleOf`'s own reasoning,
  /// reimplemented here rather than shared, since that method is private to that widget).
  String _titleOf(Tr tr) => switch ((view, toolsView)) {
    (OcptBudgetView.dashboard, _) => tr.budgetHeaderDashboardTitle,
    (OcptBudgetView.expenses, _) => tr.budgetHeaderTitle,
    (OcptBudgetView.resources, _) => tr.budgetHeaderResourcesTitle,
    (OcptBudgetView.tools, OcptBudgetToolsView.cashFlow) => tr.budgetHeaderCashJournalTitle,
    (OcptBudgetView.tools, OcptBudgetToolsView.logistics) => tr.budgetHeaderLogisticsTitle,
    (OcptBudgetView.tools, OcptBudgetToolsView.sharing) => tr.budgetHeaderSharingTitle,
  };

  /// Get the current route's own one-line subtitle, exactly as the header band prints it.
  String _subtitleOf(Tr tr) => switch ((view, toolsView)) {
    (OcptBudgetView.dashboard, _) => tr.budgetHeaderDashboardSubtitle,
    (OcptBudgetView.expenses, _) => tr.budgetHeaderSubtitle,
    (OcptBudgetView.resources, _) => tr.budgetHeaderFinancingSubtitle,
    (OcptBudgetView.tools, OcptBudgetToolsView.cashFlow) => tr.budgetHeaderCashJournalSubtitle,
    (OcptBudgetView.tools, OcptBudgetToolsView.logistics) => tr.budgetHeaderLogisticsSubtitle,
    (OcptBudgetView.tools, OcptBudgetToolsView.sharing) => tr.budgetHeaderSharingSubtitle,
  };

  /// Get the current route's own explanation, one short paragraph per entry — the substance
  /// `docs/architecture/budget.md` states, in plain language, with every cross-reference to a
  /// figure or another route worded exactly as its own label or chip already reads.
  ///
  /// **No route opens on a shared capture-band paragraph any more.** The band that used to sit atop
  /// three views is gone, and each route says for itself how a movement is recorded on it:
  /// `expenses`, `resources` and `tools › sharing` each name the header's own single `New` button
  /// and the wizard behind it, differing only in which answer that page promotes;
  /// `tools › cashFlow` says the statement itself is only read, beside the `À venir` section it now
  /// carries. Each of those three paragraphs is handed the very same [Tr.budgetHeaderNewAction]
  /// label the band above draws, so the help never names a control by a word the screen does not
  /// use.
  ///
  /// [OcptBudgetView.dashboard]'s own four paragraphs work through what the chain above already
  /// introduces — the tiles, the needs/resources balance band and the standing alerts, each in the
  /// order they draw. There is no fifth paragraph for a feed card any more: the dashboard
  /// summarises the other pages and nothing else, and a card that only ever navigated elsewhere
  /// left with it.
  List<String> _bodyOf(Tr tr) => switch ((view, toolsView)) {
    (OcptBudgetView.dashboard, _) => [
      tr.budgetHelpDashboardBody1,
      tr.budgetHelpDashboardBody2(tr.budgetHeaderExpensesSegmentLabel),
      tr.budgetHelpDashboardBody3,
      tr.budgetHelpDashboardBody4(tr.budgetHeaderDashboardSegmentLabel),
    ],
    (OcptBudgetView.tools, OcptBudgetToolsView.logistics) => [
      tr.budgetHelpLogisticsBody1,
      tr.budgetHelpLogisticsBody2,
      tr.budgetHelpLogisticsBody3,
      tr.budgetHelpLogisticsBody4,
      tr.budgetHelpLogisticsBody5(tr.budgetHeaderExpensesSegmentLabel),
    ],
    (OcptBudgetView.tools, OcptBudgetToolsView.cashFlow) => [
      tr.budgetHelpCashFlowIntro(tr.budgetHeaderExpensesSegmentLabel),
      tr.budgetHelpCashFlowBody1(tr.budgetCashJournalColumnDebit, tr.budgetCashJournalColumnCredit),
      tr.budgetHelpCashFlowBody2(tr.budgetCostTrackingOffQuoteLabel),
      tr.budgetHelpCashFlowBody3(tr.budgetCashJournalColumnBalance),
      tr.budgetHelpCashFlowBody4(tr.budgetCashUpcomingSectionTitle),
      tr.budgetHelpCashFlowBody5(tr.documentFileDownloadAction),
    ],
    (OcptBudgetView.expenses, _) => [
      tr.budgetHelpExpensesBody1(tr.budgetCostTrackingColumnQuote),
      tr.budgetHelpExpensesBody2(
        tr.budgetCostTrackingColumnPaid,
        tr.budgetCostTrackingColumnCommitted,
      ),
      tr.budgetHelpExpensesBody3(tr.budgetHeaderNewAction),
      tr.budgetHelpExpensesBody4(
        tr.budgetCostTrackingOffQuoteLabel,
        tr.budgetCostTrackingColumnPaid,
      ),
      tr.budgetHelpExpensesBody5,
      tr.budgetHelpExpensesBody6(
        tr.budgetCostTrackingColumnFinalCost,
        tr.budgetCostTrackingColumnPaid,
        tr.budgetCostTrackingColumnCommitted,
        // The detail panel's own field label, not the table's retired column of the same name: the
        // estimate to complete is typed there and nowhere else.
        tr.budgetInspectorAccountEstimateToCompleteFieldLabel,
        tr.budgetInspectorAccountEstimateToCompleteDeriveAction,
      ),
      tr.budgetHelpExpensesBody7(
        tr.budgetCostTrackingColumnVariance,
        tr.budgetCostTrackingColumnPaid,
        tr.budgetCostTrackingColumnCommitted,
        tr.budgetCostTrackingColumnFinalCost,
      ),
    ],
    (OcptBudgetView.resources, _) => [
      tr.budgetHelpResourcesBody1,
      tr.budgetHelpResourcesBody2(
        tr.budgetFinancingColumnDossier,
        tr.budgetFinancingRecordReceiptAction,
      ),
      tr.budgetHelpResourcesBody3(tr.budgetHeaderNewAction),
      tr.budgetHelpResourcesBody4,
      tr.budgetHelpResourcesBody5(
        tr.budgetResourceDialogReimbursableFieldLabel,
        tr.budgetHeaderSharingSegmentLabel,
      ),
      tr.budgetHelpResourcesBody6(
        tr.budgetFinancingColumnReceived,
        tr.budgetDetailStepPromisedLabel,
      ),
    ],
    (OcptBudgetView.tools, OcptBudgetToolsView.sharing) => [
      tr.budgetHelpSharingBody1(tr.budgetHeaderResourcesSegmentLabel),
      tr.budgetHelpSharingBody2,
      tr.budgetHelpSharingBody3(tr.budgetHeaderNewAction),
      tr.budgetHelpSharingBody4,
    ],
  };
}

/// The chain every route but `tools › regie` opens with: the states the current route's own
/// rows pass through, left to right.
class _OcptBudgetHelpChain extends StatelessWidget {
  /// The chain's own steps, each a (word, caption) pair, in order.
  final List<(String label, String caption)> steps;

  /// Which of [steps] is "you are here", or null while none is.
  final int? highlightedIndex;

  /// What the highlighted step announces beside its own word — spoken, never drawn, mirroring
  /// [_OcptBudgetHelpChainCell]'s own reasoning.
  final String currentStepBadge;

  /// Class constructor
  const _OcptBudgetHelpChain({
    required this.steps,
    required this.highlightedIndex,
    required this.currentStepBadge,
  });

  /// Build the budget help chain as a [Table].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Table(
      border: TableBorder.all(
        color: theme.colorScheme.outlineVariant,
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
      ),
      children: [
        TableRow(
          children: [
            for (var index = 0; index < steps.length; index++)
              _OcptBudgetHelpChainCell(
                label: steps[index].$1,
                caption: steps[index].$2,
                isHighlighted: index == highlightedIndex,
                currentStepBadge: currentStepBadge,
              ),
          ],
        ),
      ],
    );
  }
}

/// One cell of [_OcptBudgetHelpChain] — a state's own word, its caption underneath, filled with the
/// accent wash and set in bold once [isHighlighted] says this is the step the reader is currently
/// standing in.
///
/// **The current cell wears no extra words of its own**, only the wash and the weight — the very
/// two signals the header's own chips already use for the same fact, and a three- or four-cell
/// table is not improved by a sentence repeating what its own highlight says. [currentStepBadge] is
/// therefore announced rather than drawn: it rides the cell's [Semantics] label, so a screen reader
/// still hears which step the reader stands on, and the wash never has to carry the meaning alone —
/// colour by itself would say nothing in high contrast, nothing to a colour-blind reader and
/// nothing at all to a screen reader (`_OcptBudgetHelpMapDataCell`'s own reasoning applies here as
/// well).
class _OcptBudgetHelpChainCell extends StatelessWidget {
  /// The step's own word — the very ARB key the screen itself draws for it.
  final String label;

  /// The short caption under [label], naming where that figure comes from.
  final String caption;

  /// Whether this step is the current route's own.
  final bool isHighlighted;

  /// What this cell announces, beside [label], while [isHighlighted] — spoken, never drawn.
  final String currentStepBadge;

  /// Class constructor
  const _OcptBudgetHelpChainCell({
    required this.label,
    required this.caption,
    required this.isHighlighted,
    required this.currentStepBadge,
  });

  /// Build the budget help chain cell as a [Semantics].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      label: isHighlighted ? "$label, $currentStepBadge" : label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        color: isHighlighted
            ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: isHighlighted ? theme.colorScheme.primary : null,
                fontWeight: isHighlighted ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
