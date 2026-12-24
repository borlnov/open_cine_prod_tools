// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'budget_mode_scenarios_test_doubles.dart';

/// Run the tests of the budget mode on a phone.
void main() {
  final harness = BudgetScenarioHarness();
  const phone = Size(600, 960);
  final sheet = find.byKey(const Key("workspace-sheet"));

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("the panel of the toolbar opens as a whole sheet, and closes back", (tester) async {
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);

    await harness.openRightDock(tester);
    expect(tester.getSize(sheet).height, greaterThan(phone.height / 2));

    await harness.tap(tester, find.byTooltip(tr.budgetRightDockCloseTooltip));
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the help of the overflow menu opens as a whole sheet", (tester) async {
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.byType(PopupMenuButton<void>));
    await harness.tap(tester, find.text(tr.workspaceHelpTooltip));

    expect(tester.getSize(sheet).height, greaterThan(phone.height / 2));
    expect(tester.takeException(), isNull);
  });
}
