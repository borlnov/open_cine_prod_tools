// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_edit_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_name_prompt_dialog.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// Run the tests of the dialogs of the conflicts and of the name.
void main() {
  Future<StubConflictsBloc> pumpDialog(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(groups: [testConflictGroup()]));
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptConflictEditDialog(group: testConflictGroup(), deviceLabel: (id) => id),
        bloc: bloc,
        width: 1100,
      ),
    );
    await tester.pump();

    return bloc;
  }

  testWidgets('starts the result as the version in the text, and copies the other into it', (
    tester,
  ) async {
    await pumpDialog(tester);
    final tr = Tr.of(tester.element(find.byType(OcptConflictEditDialog)));

    expect(find.widgetWithText(TextField, 'Marc enters without a word.'), findsOneWidget);

    await tester.tap(find.text(tr.conflictEditCopyToResult).last);
    await tester.pump();

    expect(find.widgetWithText(TextField, 'Marc hesitates, then enters.'), findsOneWidget);
  });

  testWidgets('starts from the passage found by its context when no version is in the text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    final group = testConflictGroup(gapText: 'Rewritten since.');
    bloc.seed(testConflictsState(groups: [group]));

    await tester.pumpWidget(
      wrapWithConflicts(
        OcptConflictEditDialog(group: group, deviceLabel: (id) => id),
        bloc: bloc,
        width: 1100,
      ),
    );
    await tester.pump();

    expect(find.widgetWithText(TextField, 'Rewritten since.'), findsOneWidget);
  });

  testWidgets('says so when somebody else resolved the conflict meanwhile', (tester) async {
    final bloc = await pumpDialog(tester);
    final tr = Tr.of(tester.element(find.byType(OcptConflictEditDialog)));
    expect(find.text(tr.conflictEditResolvedByPeer('device-julie')), findsNothing);

    bloc.seed(
      testConflictsState(
        groups: [
          testConflictGroup(decisions: [testDecision()]),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(tr.conflictEditResolvedByPeer('device-julie')), findsOneWidget);
    expect(find.text(tr.conflictEditSave), findsOneWidget);
  });

  testWidgets('the name prompt offers later and continue', (tester) async {
    await tester.pumpWidget(wrapWithConflicts(const OcptNamePromptDialog()));
    final tr = Tr.of(tester.element(find.byType(OcptNamePromptDialog)));

    expect(find.text(tr.namePromptTitle), findsOneWidget);
    expect(find.text(tr.namePromptLater), findsOneWidget);
    expect(find.text(tr.namePromptContinue), findsOneWidget);
  });
}
