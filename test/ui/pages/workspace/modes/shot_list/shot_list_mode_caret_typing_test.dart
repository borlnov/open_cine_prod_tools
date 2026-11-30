// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_inspector_panel.dart';

import '../../widgets/ocpt_caret_typing_test_doubles.dart';
import 'shot_list_mode_scenarios_test_doubles.dart';

/// Run the tests of typing in a long text of the shot list while another device writes it.
void main() {
  final harness = ShotListScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the mode on a shot whose framing is the long text under test.
  Future<CaretTypingHooks> prepare(WidgetTester tester) async {
    final shotIds = await harness.seedShots(1);
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
    await tester.pumpAndSettle();
    final bloc = BlocProvider.of<OcptShotListBloc>(
      tester.element(find.byType(OcptShotInspectorPanel)),
    );

    return caretHooksOf(
      tester: tester,
      database: harness.database,
      field: harness.inspectorField(tr.shotListColumnFraming),
      table: 'shots',
      rowId: shotIds.single,
      sqlColumn: 'framing',
      dartColumn: 'framing',
      reload: () => bloc.reload({OcptShotListReloadScope.snapshot}),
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
