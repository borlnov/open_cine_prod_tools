// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_scene_panel.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../widgets/ocpt_caret_typing_test_doubles.dart';
import 'breakdown_mode_scenarios_test_doubles.dart';

/// Run the tests of typing in a long text of the breakdown while another device writes it.
void main() {
  final harness = BreakdownScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the mode on the first scene, whose notes are the long text under test.
  Future<CaretTypingHooks> prepare(WidgetTester tester) async {
    final sceneId = (await harness.readScenes()).first.id;
    await harness.projectsManager.breakdownService
        .updateSceneBreakdown(database: harness.database, sceneId: sceneId, notes: const Value('x'))
        .okOrFail;
    final rowId =
        (await harness.database
                .customSelect(
                  'SELECT id FROM scene_breakdowns WHERE scene_id = ?',
                  variables: [Variable<String>(sceneId)],
                )
                .getSingle())
            .read<String>('id');
    await harness.mount(tester);
    await harness.tap(
      tester,
      find
          .descendant(of: find.byType(OcptBreakdownScenePanel), matching: find.byType(InkWell))
          .first,
    );
    await harness.openRightDock(tester);
    final tr = harness.trOf(tester);
    final bloc = BlocProvider.of<OcptBreakdownBloc>(
      tester.element(find.byType(OcptBreakdownScenePanel)),
    );

    return caretHooksOf(
      tester: tester,
      database: harness.database,
      field: harness.fieldLabelled(tr.breakdownSceneNotesLabel),
      table: 'scene_breakdowns',
      rowId: rowId,
      sqlColumn: 'notes',
      dartColumn: 'notes',
      reload: () => bloc.reload({OcptBreakdownReloadScope.snapshot}),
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
