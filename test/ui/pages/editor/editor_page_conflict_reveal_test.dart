// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_page.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:super_editor/super_editor.dart';

import '../workspace/widgets/ocpt_conflicts_test_doubles.dart';
import 'editor_page_scenarios_test_doubles.dart';

/// Run the tests of the screenplay landing on a conflict's passage when it is opened for it.
void main() {
  BlinkController.indeterminateAnimationsEnabled = false;

  final harness = EditorScenarioHarness();

  setUpAll(harness.setUpAll);
  tearDownAll(harness.tearDownAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the editor page asked to land on the card [conflictId], over a conflicts bloc holding
  /// a card about the second scene's action.
  Future<void> mountRevealing(WidgetTester tester, String conflictId) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    final group = testConflictGroup(
      winnerText: 'Something moves in the dark.',
      loserText: 'Nothing moves.',
      contextBefore: 'EXT. GARDEN - NIGHT\n',
      contextAfter: '',
    );
    bloc.seed(testConflictsState(groups: [group]));
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      harness.wrap(
        BlocProvider<OcptConflictsBloc>.value(
          value: bloc,
          child: OcptEditorPage(revealRequest: OcptScreenplayRevealRequest(conflictId: conflictId)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lands the caret on the passage of the card it was opened for', (tester) async {
    await mountRevealing(tester, 'conflict-1');

    final offset = scenarioSampleText.indexOf('Something moves in the dark.');
    expect(harness.rawText(tester), scenarioSampleText);
    expect(harness.rawSelection(tester).baseOffset, offset);
  });

  testWidgets('a card that is gone leaves the caret where it is, and the screenplay opens', (
    tester,
  ) async {
    await mountRevealing(tester, 'a-card-decided-since');

    expect(harness.rawText(tester), scenarioSampleText);
    expect(harness.rawSelection(tester).baseOffset, isNot(scenarioSampleText.indexOf('Something')));
  });
}
