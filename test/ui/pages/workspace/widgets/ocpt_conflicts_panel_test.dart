// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_state.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// A workspace bloc showing the episode `ep-2` and recording the events it is sent: it answers
/// what the panel reads of it and nothing else.
class _RecordingWorkspaceBloc extends Fake implements OcptWorkspaceBloc {
  /// The events the panel sent, oldest first.
  final List<BlocEventForMixin> events = [];

  /// The episode on screen.
  @override
  OcptWorkspaceState get state => const OcptWorkspaceState(
    isLoading: false,
    mode: OcptWorkspaceMode.screenplay,
    revealRequest: null,
    episodes: [],
    selectedEpisodeId: 'ep-2',
    phoneModeOrder: OcptWorkspaceMode.values,
  );

  /// Record [event] instead of handling it.
  @override
  void add(BlocEventForMixin event) => events.add(event);
}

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

  testWidgets('falls back to the unnamed label of a device nobody named', (tester) async {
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
          '${tr.deviceUnnamedLabel} · a3f',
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
          testConflictGroup(decisions: [testDecision(choice: OcptConflictChoice.takeOther)]),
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
    final second = testDecision(
      choice: OcptConflictChoice.takeOther,
      deviceId: 'device-own',
      outcomeText: 'Marc hesitates, then enters.',
    );
    await pumpPanel(
      tester,
      testConflictsState(
        groups: [
          testConflictGroup(decisions: [first, second]),
        ],
      ),
    );

    final tr = trOf(tester);
    final note = find.textContaining(tr.conflictReopenedNote('').trim());
    expect(note, findsOneWidget);
    final noteText = tester.widget<Text>(note).data!;
    expect(noteText, contains('Julie'));
    expect(noteText, contains(tr.conflictYouLabel));
  });

  testWidgets('shows the three outcomes that stand, each of the two others takable', (
    tester,
  ) async {
    final decisions = [
      testDecision(outcomeText: 'Marc enters.'),
      testDecision(deviceId: 'device-own', outcomeText: 'Marc waits.'),
      testDecision(deviceId: 'device-lea', outcomeText: 'Marc leaves.'),
    ];
    final group = testConflictGroup(decisions: decisions);
    expect(group.verdict.candidates, hasLength(3));
    final bloc = await pumpPanel(tester, testConflictsState(groups: [group]));

    for (final decision in decisions) {
      expect(find.text(decision.outcomeText), findsOneWidget);
    }
    final tr = trOf(tester);
    final takeButtons = find.text(tr.conflictActionTakeVersion);
    expect(takeButtons, findsNWidgets(2));

    for (var i = 0; i < 2; i++) {
      bloc.events.clear();
      await tester.tap(takeButtons.at(i));
      await tester.pump();

      final event = bloc.events.single as OcptConflictsResolveRequestedEvent;
      expect(event.choice, OcptConflictChoice.takeOther);
      expect(event.takenDecisionId, group.others[i].id);
    }
    // The two ids are those of the outcomes that are not in the text.
    expect(group.others.map((d) => d.id).toSet(), hasLength(2));
    expect(group.others, isNot(contains(group.verdict.located)));
  });

  testWidgets('shows the empty state when mounted with no bloc at all', (tester) async {
    await tester.pumpWidget(
      wrapWithConflicts(const OcptConflictsPanel(mode: OcptWorkspaceMode.shotList)),
    );
    await tester.pump();

    expect(find.text(trOf(tester).conflictsEmpty), findsOneWidget);
  });

  /// Mount the panel of [mode] over a card about the episode `screenplay-1`, with the workspace
  /// showing `ep-2`.
  Future<(_RecordingWorkspaceBloc, bool Function())> pumpAwayFromPassage(
    WidgetTester tester, {
    required OcptWorkspaceMode mode,
    required OcptConflictGroup group,
  }) async {
    final conflicts = StubConflictsBloc();
    addTearDown(conflicts.close);
    conflicts.seed(testConflictsState(groups: [group], isAllModes: true));
    final workspace = _RecordingWorkspaceBloc();
    var isHandled = false;
    await tester.pumpWidget(
      RepositoryProvider<OcptWorkspaceBloc>.value(
        value: workspace,
        child: wrapWithConflicts(
          OcptConflictsPanel(mode: mode, onGoToRequested: (_) => isHandled = true),
          bloc: conflicts,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(trOf(tester).conflictActionGoTo));

    return (workspace, () => isHandled);
  }

  testWidgets('going to a passage of another episode switches the episode and reveals it', (
    tester,
  ) async {
    final (workspace, isHandled) = await pumpAwayFromPassage(
      tester,
      mode: OcptWorkspaceMode.screenplay,
      group: testConflictGroup(),
    );

    final event = workspace.events.single as OcptWorkspaceModeSelectedEvent;
    expect(event.mode, OcptWorkspaceMode.screenplay);
    expect(event.episodeId, 'screenplay-1');
    expect(event.revealRequest, const OcptScreenplayRevealRequest(conflictId: 'conflict-1'));
    expect(isHandled(), isFalse);
  });

  testWidgets('going to a passage from another mode opens the screenplay on it', (tester) async {
    final (workspace, isHandled) = await pumpAwayFromPassage(
      tester,
      mode: OcptWorkspaceMode.shotList,
      group: testConflictGroup(),
    );

    final event = workspace.events.single as OcptWorkspaceModeSelectedEvent;
    expect(event.mode, OcptWorkspaceMode.screenplay);
    expect(event.revealRequest, isA<OcptScreenplayRevealRequest>());
    expect(isHandled(), isFalse);
  });
}
