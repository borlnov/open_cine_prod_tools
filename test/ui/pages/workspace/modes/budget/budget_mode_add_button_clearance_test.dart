// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_centre.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_dashboard.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financing_total_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_project_version_card.dart';

import '../../../../../ocpt_result_expectations.dart';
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

/// Load the app's own font, the test font being far wider than the one the app draws with.
Future<void> _loadFont() async {
  final loader = FontLoader("Roboto");
  for (final weight in ["Regular", "Medium", "SemiBold", "Bold"]) {
    loader.addFont(
      Future.value(
        ByteData.sublistView(File("assets/fonts/roboto/Roboto-$weight.ttf").readAsBytesSync()),
      ),
    );
  }
  await loader.load();
}

/// Run the tests of the room the budget views leave under the floating add button.
void main() {
  final harness = BudgetScenarioHarness();

  setUpAll(() async {
    await harness.setUpAll();
    await _loadFont();
  });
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

  testWidgets("a view with a pinned foot scrolls it clear of the button on a phone", (
    tester,
  ) async {
    await seed();
    await harness.mount(tester, size: const Size(390, 844));
    final tr = harness.trOf(tester);
    await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);

    await _scrollToEnd(tester, find.byType(OcptBudgetCentre));

    expect(
      tester.getRect(find.text(tr.budgetAccountCreationAction)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(FloatingActionButton)).top),
    );
  });

  testWidgets("the resources total scrolls clear of the button", (tester) async {
    await harness.seedResource("Regional grant", 20000);
    await harness.mount(tester, size: const Size(390, 844));
    final tr = harness.trOf(tester);
    await harness.tapHeader(tester, tr.budgetHeaderResourcesSegmentLabel);

    await _scrollToEnd(tester, find.byType(OcptBudgetCentre));

    expect(
      tester.getRect(find.byType(OcptBudgetFinancingTotalRow)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(FloatingActionButton)).top),
    );
  });

  testWidgets("a previewed version leaves no room under the dashboard", (tester) async {
    await seed();
    expect(
      await harness.projectsManager.createProjectVersion(name: "v1", note: "").maybeValueOrFail,
      isNotNull,
    );
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleRightDockTooltip));
    await harness.tap(tester, find.text(tr.budgetRightDockVersionsTabLabel));
    await tester.tapAt(
      tester.getTopLeft(find.byType(OcptProjectVersionCard)) + const Offset(24, 12),
    );
    await harness.pumpUntil(
      tester,
      () => harness.isShown(find.text(tr.workspaceReadOnlyBannerExitAction)),
    );
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    final list = tester.widget<ListView>(
      find.descendant(of: find.byType(OcptBudgetDashboard), matching: find.byType(ListView)),
    );
    expect(list.padding, EdgeInsets.zero);
  });

  for (final size in const [Size(320, 568), Size(390, 440)]) {
    for (final textScale in [1.0, 1.3]) {
      testWidgets("no view overflows on a $size screen, at text scale $textScale", (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await seed();
        await harness.seedResource("Regional grant", 20000);
        await harness.seedAllowance("Fuel");
        await harness.mount(tester, size: size);
        final tr = harness.trOf(tester);
        final overflows = <String>[];

        void note(String view) {
          final exception = tester.takeException();
          if (exception != null) {
            overflows.add("$view: $exception");
          }
        }

        note("dashboard");
        await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);
        note("expenses");
        await harness.tapHeader(tester, tr.budgetHeaderResourcesSegmentLabel);
        note("resources");
        for (final (label, name) in [
          (tr.budgetHeaderCashFlowSegmentLabel, "cash flow"),
          (tr.budgetHeaderLogisticsSegmentLabel, "logistics"),
          (tr.budgetHeaderSharingSegmentLabel, "sharing"),
        ]) {
          await harness.tapHeader(tester, tr.budgetHeaderToolsSegmentLabel);
          await harness.tapHeader(tester, label);
          note(name);
        }

        expect(overflows, isEmpty);
      });
    }
  }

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
