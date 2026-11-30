// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_detail.dart';

import '../../widgets/ocpt_caret_typing_test_doubles.dart';
import 'budget_mode_scenarios_test_doubles.dart';

/// Run the tests of typing in a long text of the budget while another device writes it.
void main() {
  final harness = BudgetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the mode on a quote line whose notes are the long text under test.
  Future<CaretTypingHooks> prepare(WidgetTester tester) async {
    final accountId = await harness.seedAccount('Camera');
    final lineId = await harness.seedLine(accountId, 'Camera deposit');
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);
    await harness.tap(tester, find.byIcon(Icons.keyboard_arrow_right).first);
    await harness.tap(tester, find.text('Camera deposit'));
    final bloc = BlocProvider.of<OcptBudgetBloc>(tester.element(find.byType(OcptBudgetDetail)));

    return caretHooksOf(
      tester: tester,
      database: harness.database,
      field: harness.fieldLabelled(tr.budgetLineNotesFieldLabel),
      table: 'budget_lines',
      rowId: lineId,
      sqlColumn: 'notes',
      dartColumn: 'notes',
      reload: () => bloc.reload({OcptBudgetReloadScope.snapshot}),
      flushAll: bloc.flushAllPendingWrites,
      pumpUntil: harness.pumpUntil,
    );
  }

  testWidgets('a text another device wrote while nobody typed keeps the caret and the keystrokes', (
    tester,
  ) async {
    await expectConflictFreeTyping(tester, await prepare(tester));
  });

  testWidgets(
    'a text another device wrote over a typed one leaves it, the caret and the conflict',
    (tester) async {
      await expectConflictingTyping(tester, await prepare(tester));
    },
  );
}
