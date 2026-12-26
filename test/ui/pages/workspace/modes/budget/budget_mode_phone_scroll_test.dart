// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_centre.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_view_scroller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_phone_sheet.dart';

import 'budget_mode_scenarios_test_doubles.dart';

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

/// The vertical scrollables of the view shown, the view scroller's own being the first one.
Finder _verticalScrollables() => find.descendant(
  of: find.byType(OcptBudgetViewScroller),
  matching: find.byWidgetPredicate(
    (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
  ),
);

/// Get the offsets of the vertical scrollables of the view shown.
List<double> _offsets(WidgetTester tester) => [
  for (final state in tester.stateList<ScrollableState>(_verticalScrollables()))
    state.position.pixels,
];

/// Get the point a finger drags the list of the view shown from: the middle of what is visible of
/// the innermost list, or of the view when it has none.
Offset _dragPoint(WidgetTester tester) {
  final view = tester.getRect(find.byType(OcptBudgetViewScroller));
  final lists = _verticalScrollables().evaluate().length;
  var shown = view;
  if (lists > 1) {
    final list = tester.getRect(_verticalScrollables().at(1)).intersect(view);
    if (list.height > 40) {
      shown = list;
    }
  }

  return shown.center;
}

/// Drag the list of the view shown by [dy] until nothing moves any more.
Future<void> _dragAll(WidgetTester tester, double dy) async {
  for (var i = 0; i < 14; i++) {
    await tester.dragFrom(_dragPoint(tester), Offset(0, dy));
    await tester.pumpAndSettle();
  }
}

/// Run the tests of how a finger reaches both ends of the budget views on a phone.
void main() {
  final harness = BudgetScenarioHarness();

  setUpAll(() async {
    await harness.setUpAll();
    await _loadFont();
  });
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed enough figures for every view to run past a phone.
  Future<void> seed() async {
    for (var i = 0; i < 8; i++) {
      final accountId = await harness.seedAccount("Account$i");
      await harness.seedDebit("Debit$i", 1500, accountId: accountId);
      await harness.seedResource("Resource$i", 20000);
      await harness.seedAllowance("Allowance$i");
      await harness.seedShare("Share$i", sharePermille: 100);
    }
  }

  /// Check that a finger reaches the foot of the view shown, above the floating button, and then
  /// its top again.
  Future<void> expectBothEndsReached(WidgetTester tester, String view) async {
    final top = _offsets(tester);
    await _dragAll(tester, -200);
    final end = _offsets(tester);
    for (final state in tester.stateList<ScrollableState>(_verticalScrollables())) {
      expect(state.position.extentAfter, closeTo(0, 0.5), reason: "$view, the end");
    }
    expect(end, isNotEmpty);

    await _dragAll(tester, 200);
    expect(_offsets(tester), top, reason: "$view, the top again");
    expect(tester.takeException(), isNull, reason: view);
  }

  /// Show [view], a segment of the header, under the tools drawer when [isTool].
  Future<void> show(WidgetTester tester, String view, {bool isTool = false}) async {
    if (isTool) {
      await harness.tapHeader(tester, harness.trOf(tester).budgetHeaderToolsSegmentLabel);
    }
    await harness.tapHeader(tester, view);
  }

  for (final size in const [Size(390, 844), Size(360, 640), Size(320, 568)]) {
    testWidgets("a finger reaches both ends of every view on a $size screen", (tester) async {
      await seed();
      await harness.mount(tester, size: size);
      final tr = harness.trOf(tester);

      await expectBothEndsReached(tester, "dashboard");
      for (final (view, isTool) in [
        (tr.budgetHeaderExpensesSegmentLabel, false),
        (tr.budgetHeaderResourcesSegmentLabel, false),
        (tr.budgetHeaderCashFlowSegmentLabel, true),
        (tr.budgetHeaderLogisticsSegmentLabel, true),
        (tr.budgetHeaderSharingSegmentLabel, true),
      ]) {
        await show(tester, view, isTool: isTool);
        await expectBothEndsReached(tester, view);
      }
    });
  }

  testWidgets("a fling carries past the end of a list", (tester) async {
    await seed();
    await harness.mount(tester, size: const Size(320, 568));
    await show(tester, harness.trOf(tester).budgetHeaderExpensesSegmentLabel);

    for (var i = 0; i < 4; i++) {
      await tester.flingFrom(_dragPoint(tester), const Offset(0, -200), 3000);
      await tester.pumpAndSettle();
    }

    for (final state in tester.stateList<ScrollableState>(_verticalScrollables())) {
      expect(state.position.extentAfter, closeTo(0, 0.5));
    }
  });

  for (final (name, row, isResources) in [
    ("Expenses", r"^Account\d", false),
    ("Resources", r"^Resource\d", true),
  ]) {
    testWidgets("a finger reaches both ends of $name under the half sheet", (tester) async {
      await seed();
      await harness.mount(tester, size: const Size(390, 844));
      final tr = harness.trOf(tester);
      await show(
        tester,
        isResources ? tr.budgetHeaderResourcesSegmentLabel : tr.budgetHeaderExpensesSegmentLabel,
      );
      if (isResources) {
        // The families come folded, and the first one holds the resources.
        await harness.tap(tester, find.byIcon(Icons.keyboard_arrow_right).first);
      }
      await harness.tap(tester, find.textContaining(RegExp(row)).first);
      expect(find.byType(OcptWorkspacePhoneSheet), findsOneWidget);

      await expectBothEndsReached(tester, name);
    });
  }

  testWidgets("a tablet and a desktop scroll their list alone", (tester) async {
    await seed();
    for (final width in [700.0, 1200.0]) {
      await harness.mount(tester, size: Size(width, 700));
      await show(tester, harness.trOf(tester).budgetHeaderExpensesSegmentLabel);

      await _dragAll(tester, -200);

      expect(_offsets(tester).first, 0);
      expect(
        tester.getRect(find.byType(OcptBudgetViewScroller)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(OcptBudgetCentre)).bottom),
      );
    }
  });
}
