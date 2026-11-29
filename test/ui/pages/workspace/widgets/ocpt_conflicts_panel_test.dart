// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_resolution_record.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_panel.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// Run the tests of the `Conflicts` panel every mode's dock hosts.
void main() {
  /// Mount the panel of [mode] over [state], and answer its stub bloc.
  Future<StubConflictsBloc> pumpPanel(
    WidgetTester tester,
    OcptConflictsState initial, {
    OcptWorkspaceMode mode = OcptWorkspaceMode.screenplay,
    void Function(OcptConflictGroup group)? onGoTo,
  }) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(initial);
    await tester.pumpWidget(
      wrapWithConflicts(
        OcptConflictsPanel(mode: mode, onGoToRequested: onGoTo),
        bloc: bloc,
      ),
    );
    await tester.pump();

    return bloc;
  }

  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptConflictsPanel)));

  testWidgets('shows the open cards of the mode with their two versions and who wrote them', (
    tester,
  ) async {
    await pumpPanel(tester, testConflictsState(groups: [testConflictGroup()]));

    final tr = trOf(tester);
    expect(find.text(tr.conflictsLocationScreenplayPassage(4)), findsOneWidget);
    expect(find.text('Marc enters without a word.'), findsOneWidget);
    expect(find.text('Marc hesitates, then enters.'), findsOneWidget);
    expect(
      find.text(
        tr.conflictVersionAuthorship(
          tr.conflictKeptLabel,
          'Julie',
          tr.homeRelativeTimeMinutesAgo(12),
        ),
      ),
      findsWidgets,
    );
    expect(
      find.text(
        tr.conflictVersionAuthorship(
          tr.conflictLostLabel,
          tr.conflictYouLabel,
          tr.homeRelativeTimeMinutesAgo(12),
        ),
      ),
      findsWidgets,
    );
  });

  testWidgets('falls back to the presence label of a device nobody named', (tester) async {
    await pumpPanel(
      tester,
      testConflictsState(
        groups: [testConflictGroup(winnerDeviceId: 'device-without-name-a3f')],
        names: const {},
      ),
    );

    final tr = trOf(tester);
    expect(
      find.text(
        tr.conflictVersionAuthorship(
          tr.conflictKeptLabel,
          'a3f',
          tr.homeRelativeTimeMinutesAgo(12),
        ),
      ),
      findsWidgets,
    );
  });

  testWidgets('the scope toggle counts the open conflicts of the mode and of all of them', (
    tester,
  ) async {
    final bloc = await pumpPanel(
      tester,
      testConflictsState(
        groups: [
          testConflictGroup(id: 'a'),
          testConflictGroup(id: 'b', mode: OcptWorkspaceMode.shotList),
        ],
      ),
    );

    final tr = trOf(tester);
    expect(find.text(tr.conflictsScopeThisMode(1)), findsOneWidget);
    expect(find.text(tr.conflictsScopeAllModes(2)), findsOneWidget);
    expect(find.text(tr.conflictActionKeep), findsOneWidget);

    await tester.tap(find.text(tr.conflictsScopeAllModes(2)));
    expect(bloc.events.single, const OcptConflictsScopeSelectedEvent(isAllModes: true));
  });

  testWidgets('shows the cards of every mode once the scope is all of them', (tester) async {
    await pumpPanel(
      tester,
      testConflictsState(
        isAllModes: true,
        groups: [
          testConflictGroup(id: 'a'),
          testConflictGroup(id: 'b', mode: OcptWorkspaceMode.shotList),
        ],
      ),
    );

    expect(find.text(trOf(tester).conflictActionKeep), findsNWidgets(2));
  });

  testWidgets('the actions ask the bloc for the decision', (tester) async {
    final group = testConflictGroup();
    final bloc = await pumpPanel(tester, testConflictsState(groups: [group]));
    final tr = trOf(tester);

    await tester.tap(find.text(tr.conflictActionKeep));
    await tester.tap(find.text(tr.conflictActionTakeOther));

    expect(bloc.events, [
      OcptConflictsResolveRequestedEvent(group: group, choice: OcptConflictChoice.keep),
      OcptConflictsResolveRequestedEvent(group: group, choice: OcptConflictChoice.takeOther),
    ]);
  });

  testWidgets('withholds taking the other version when the passage cannot be found, and says why', (
    tester,
  ) async {
    await pumpPanel(tester, testConflictsState(groups: [testConflictGroup(canTakeOther: false)]));

    final tr = trOf(tester);
    expect(find.text(tr.conflictActionTakeOther), findsNothing);
    expect(find.text(tr.conflictActionKeep), findsOneWidget);
    expect(find.text(tr.conflictActionEdit), findsOneWidget);
    expect(find.text(tr.conflictPassageGoneNote), findsOneWidget);
  });

  testWidgets('withholds every action under a read-only preview', (tester) async {
    await pumpPanel(tester, testConflictsState(groups: [testConflictGroup()], isReadOnly: true));

    final tr = trOf(tester);
    expect(find.text(tr.conflictActionKeep), findsNothing);
    expect(find.text(tr.conflictActionTakeOther), findsNothing);
    expect(find.text(tr.conflictActionEdit), findsNothing);
    expect(find.text('Marc enters without a word.'), findsOneWidget);
  });

  testWidgets('a whole-text conflict offers keep and take the other only, with the text cut', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      testConflictsState(
        groups: [
          testConflictGroup(
            kind: OcptSyncConflictKind.screenplayFullText,
            winnerText: '',
            loserText: 'x' * 1000,
          ),
        ],
      ),
    );

    final tr = trOf(tester);
    expect(find.text(tr.conflictActionKeep), findsOneWidget);
    expect(find.text(tr.conflictActionTakeOther), findsOneWidget);
    expect(find.text(tr.conflictActionEdit), findsNothing);
    expect(find.text(tr.conflictsLocationScreenplayWholeText), findsOneWidget);
    expect(find.text('${'x' * 240}…'), findsOneWidget);
  });

  testWidgets('offers going to the passage of the mode through its own handler', (tester) async {
    final group = testConflictGroup();
    OcptConflictGroup? reached;
    await pumpPanel(tester, testConflictsState(groups: [group]), onGoTo: (card) => reached = card);

    await tester.tap(find.text(trOf(tester).conflictActionGoTo));

    expect(reached, group);
  });

  testWidgets('keeps the resolved cards in a collapsed section, with who decided what', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      testConflictsState(
        groups: [
          testConflictGroup(
            isOpen: false,
            record: testDecision(choice: OcptConflictChoice.takeOther),
          ),
        ],
      ),
    );

    final tr = trOf(tester);
    expect(find.text(tr.conflictsEmpty), findsOneWidget);
    expect(find.text(tr.conflictResolvedSection(1)), findsOneWidget);
    expect(find.text(tr.conflictResolvedTakeOther('Julie')), findsNothing);

    await tester.tap(find.text(tr.conflictResolvedSection(1)));
    await tester.pumpAndSettle();

    expect(find.textContaining(tr.conflictResolvedTakeOther('Julie')), findsOneWidget);
    expect(find.text(tr.conflictDiscardedVersion), findsOneWidget);
  });

  testWidgets('says who decided differently when a conflict was reopened', (tester) async {
    final first = testDecision();
    final second = testDecision(choice: OcptConflictChoice.takeOther, deviceId: 'device-own');
    await pumpPanel(
      tester,
      testConflictsState(
        groups: [testConflictGroup(record: ocptMergeConflictRecords(first, second))],
      ),
    );

    final tr = trOf(tester);
    final note = find.textContaining(tr.conflictReopenedNote('').trim());
    expect(note, findsOneWidget);
    final noteText = tester.widget<Text>(note).data!;
    expect(noteText, contains('Julie'));
    expect(noteText, contains(tr.conflictYouLabel));
  });

  testWidgets('shows the empty state when mounted with no bloc at all', (tester) async {
    await tester.pumpWidget(
      wrapWithConflicts(const OcptConflictsPanel(mode: OcptWorkspaceMode.shotList)),
    );
    await tester.pump();

    expect(find.text(trOf(tester).conflictsEmpty), findsOneWidget);
  });
}
