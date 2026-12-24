// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_centre.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_dashboard.dart';

import 'budget_mode_scenarios_test_doubles.dart';

/// Scroll every scrollable of [within] to its end.
Future<void> _scrollToEnd(WidgetTester tester, Finder within) async {
  for (final element in find.descendant(of: within, matching: find.byType(Scrollable)).evaluate()) {
    final position = ((element as StatefulElement).state as ScrollableState).position;
    if (position.axis == Axis.vertical) {
      position.jumpTo(position.maxScrollExtent);
    }
  }
  await tester.pumpAndSettle();
}

/// Get the lowest edge of any words of [within].
double _lowestTextOf(WidgetTester tester, Finder within) => [
  for (final element in find.descendant(of: within, matching: find.byType(Text)).evaluate())
    tester.getRect(find.byElementPredicate((candidate) => candidate == element)).bottom,
].reduce((a, b) => a > b ? a : b);

/// Run the tests of the room the budget views leave under the floating add button.
void main() {
  final harness = BudgetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed enough figures for the dashboard to fill a phone.
  Future<void> seed() async {
    final accountId = await harness.seedAccount("Camera");
    await harness.seedLine(accountId, "Camera deposit");
    await harness.seedCommitment(accountId, "Lens order", amountCents: 3000);
    await harness.seedDebit("Taxi", 1500, accountId: accountId);
    await harness.seedShare("Producer");
  }

  for (final textScale in [1.0, 1.3]) {
    testWidgets("the dashboard scrolls clear of the button, at text scale $textScale", (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await seed();
      await harness.mount(tester, size: const Size(390, 844));

      await _scrollToEnd(tester, find.byType(OcptBudgetDashboard));

      expect(
        _lowestTextOf(tester, find.byType(OcptBudgetDashboard)),
        lessThanOrEqualTo(tester.getRect(find.byType(FloatingActionButton)).top),
      );
    });
  }

  testWidgets("a view with a pinned foot ends above the button on a phone", (tester) async {
    await seed();
    await harness.mount(tester, size: const Size(390, 844));
    final tr = harness.trOf(tester);

    await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);

    expect(
      tester.getRect(find.text(tr.budgetAccountCreationAction)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(FloatingActionButton)).top),
    );
  });

  testWidgets("a tablet keeps the views as they were", (tester) async {
    await seed();
    await harness.mount(tester, size: const Size(700, 844));

    expect(
      tester.getRect(find.byType(OcptBudgetDashboard)).bottom,
      tester.getRect(find.byType(OcptBudgetCentre)).bottom - 24,
      reason: "the dashboard fills the centre down to the band under it",
    );
  });
}
