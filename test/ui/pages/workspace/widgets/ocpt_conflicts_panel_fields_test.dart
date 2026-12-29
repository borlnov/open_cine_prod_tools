// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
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

/// A workspace bloc recording the events it is sent, answering what the panel reads of it.
class _RecordingWorkspaceBloc extends Fake implements OcptWorkspaceBloc {
  /// The events the panel sent, oldest first.
  final List<BlocEventForMixin> events = [];

  /// The workspace, on the shot list.
  @override
  OcptWorkspaceState get state => const OcptWorkspaceState(
    isLoading: false,
    mode: OcptWorkspaceMode.shotList,
    revealRequest: null,
    episodes: [],
    selectedEpisodeId: null,
    phoneModeOrder: OcptWorkspaceMode.values,
  );

  /// Record [event] instead of handling it.
  @override
  void add(BlocEventForMixin event) => events.add(event);
}

/// Run the tests of what the `Conflicts` panel shows of the conflicts on fields and rows.
void main() {
  /// Mount the panel of [mode] over [state], [width] wide.
  Future<StubConflictsBloc> pumpPanel(
    WidgetTester tester,
    OcptConflictsState state, {
    OcptWorkspaceMode mode = OcptWorkspaceMode.shotList,
    double width = 420,
    Locale? locale,
    ValueChanged<OcptConflictGoToRequest>? onGoToObject,
    OcptWorkspaceBloc? workspace,
  }) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(state);
    var panel = wrapWithConflicts(
      OcptConflictsPanel(mode: mode, onGoToObjectRequested: onGoToObject),
      bloc: bloc,
      width: width,
      locale: locale,
    );
    if (workspace != null) {
      panel = RepositoryProvider<OcptWorkspaceBloc>.value(value: workspace, child: panel);
    }
    await tester.pumpWidget(panel);
    await tester.pump();

    return bloc;
  }

  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptConflictsPanel)));

  testWidgets('the scope toggle splits the conflicts by mode, a table of no mode being in all', (
    tester,
  ) async {
    final rows = [
      testFieldRow(),
      testFieldRow(
        id: 'person',
        table: 'people',
        rowId: 'p1',
        column: 'notes',
        winner: 'Weekends only.',
        loser: 'Mondays too.',
        mode: OcptWorkspaceMode.resources,
      ),
      testFieldRow(
        id: 'free',
        table: 'project_dictionary_words',
        rowId: 'w1',
        column: 'word',
        winner: 'gaffer',
        loser: 'gafer',
        mode: null,
      ),
    ];
    await pumpPanel(tester, testConflictsState(fieldRows: rows));
    final tr = trOf(tester);

    expect(find.text('Fixed shot on the window.'), findsOneWidget);
    expect(find.text('Weekends only.'), findsNothing);
    expect(find.text(tr.conflictsScopeThisMode(1)), findsOneWidget);
    expect(find.text(tr.conflictsScopeAllModes(3)), findsOneWidget);
  });

  testWidgets('all modes lists a conflict of every mode and the mode-less one', (tester) async {
    final rows = [
      testFieldRow(),
      testFieldRow(
        id: 'person',
        table: 'people',
        rowId: 'p1',
        column: 'notes',
        winner: 'Weekends only.',
        loser: 'Mondays too.',
        mode: OcptWorkspaceMode.resources,
      ),
      testFieldRow(
        id: 'free',
        table: 'project_dictionary_words',
        rowId: 'w1',
        column: 'word',
        winner: 'gaffer',
        loser: 'gafer',
        mode: null,
      ),
    ];
    await pumpPanel(tester, testConflictsState(fieldRows: rows, isAllModes: true), width: 600);

    expect(find.text('Fixed shot on the window.'), findsOneWidget);
    expect(find.text('Weekends only.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('gaffer'), 200);
    expect(find.text('gaffer'), findsOneWidget);
  });

  testWidgets('the journal is a collapsed section that groups an object and takes back a value', (
    tester,
  ) async {
    final entries = [
      for (final (id, column, winner, loser) in [
        ('j1', 'lens', '50 mm', '35 mm'),
        ('j2', 'shotSize', 'CU', 'MS'),
        ('j3', 'abbreviation', 'GP', 'PM'),
      ])
        testFieldRow(
          id: id,
          column: column,
          winner: winner,
          loser: loser,
          kind: OcptSyncConflictKind.fieldJournal,
        ),
      testFieldRow(
        id: 'j4',
        table: 'people',
        rowId: 'p1',
        column: 'phone',
        winner: '0612',
        loser: '0611',
        kind: OcptSyncConflictKind.fieldJournal,
        mode: OcptWorkspaceMode.resources,
      ),
    ];
    final bloc = await pumpPanel(
      tester,
      testConflictsState(journal: entries, isAllModes: true),
      width: 600,
    );
    final tr = trOf(tester);

    expect(find.text(tr.conflictJournalSection(4)), findsOneWidget);
    expect(find.text(tr.conflictActionTakeBack), findsNothing);
    expect(find.textContaining('50 mm'), findsNothing);

    await tester.tap(find.text(tr.conflictJournalSection(4)));
    await tester.pump();
    // Opening the section asks for the places of its entries, which are not read before.
    expect(bloc.events.single, const OcptConflictsJournalToggledEvent(isExpanded: true));

    // The three fields of the shot are one line of the journal, the person's one another.
    expect(find.text('Shot list › Sc. 12 › Shot 12/1 · 3 fields'), findsOneWidget);
    expect(find.text('Resources › Paul Renaud · Phone'), findsOneWidget);
    expect(find.textContaining('0612 (Julie) replaced 0611'), findsOneWidget);

    await tester.tap(find.text(tr.conflictActionTakeBack));
    expect(bloc.events.whereType<OcptConflictsTakeBackRequestedEvent>().single.entry.id, 'j4');

    await tester.tap(find.text('Shot list › Sc. 12 › Shot 12/1 · 3 fields'));
    await tester.pump();
    expect(find.textContaining('Lens · 50 mm (Julie) replaced 35 mm'), findsOneWidget);
    expect(find.text(tr.conflictActionTakeBack), findsNWidgets(4));
  });

  testWidgets('a preview withholds taking a value back', (tester) async {
    await pumpPanel(
      tester,
      testConflictsState(
        journal: [testFieldRow(id: 'j1', column: 'lens', kind: OcptSyncConflictKind.fieldJournal)],
        isAllModes: true,
        isReadOnly: true,
      ),
    );
    final tr = trOf(tester);

    await tester.tap(find.text(tr.conflictJournalSection(1)));
    await tester.pump();

    expect(find.text(tr.conflictActionTakeBack), findsNothing);
  });

  testWidgets('the decided conflicts say who decided, and what was discarded', (tester) async {
    final decision = testFieldDecision(deviceId: 'device-own');
    await pumpPanel(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(decisions: [decision]),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.text(tr.conflictsEmpty), findsOneWidget);
    await tester.tap(find.text(tr.conflictResolvedSection(1)));
    await tester.pump();

    expect(find.textContaining(tr.conflictResolvedKeepField(tr.conflictYouLabel)), findsOneWidget);
    expect(find.text('Slow track towards Marc.'), findsOneWidget);
    expect(find.text(tr.conflictDiscardedVersion), findsOneWidget);
  });

  testWidgets('a deleted object that was restored reads as restored, not as a taken version', (
    tester,
  ) async {
    final decision = testFieldDecision(
      choice: OcptConflictChoice.restore,
      outcome: 'restore',
      discarded: 'leaveDeleted',
    );
    await pumpPanel(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
            mode: OcptWorkspaceMode.resources,
            decisions: [decision],
          ),
        ],
        isAllModes: true,
      ),
    );
    final tr = trOf(tester);

    await tester.tap(find.text(tr.conflictResolvedSection(1)));
    await tester.pump();

    expect(find.textContaining(tr.conflictResolvedRestore('Julie')), findsOneWidget);
    expect(find.text(tr.conflictDiscardedVersion), findsNothing);
  });

  testWidgets('going to the object of another mode switches to it with the request', (
    tester,
  ) async {
    final workspace = _RecordingWorkspaceBloc();
    await pumpPanel(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            table: 'people',
            rowId: 'p1',
            column: 'notes',
            mode: OcptWorkspaceMode.resources,
          ),
        ],
        isAllModes: true,
      ),
      workspace: workspace,
    );

    await tester.tap(find.text(trOf(tester).conflictActionGoToObject));

    final event = workspace.events.single as OcptWorkspaceModeSelectedEvent;
    expect(event.mode, OcptWorkspaceMode.resources);
    expect(
      event.revealRequest,
      isA<OcptObjectRevealRequest>()
          .having((request) => request.request.tableName, 'table', 'people')
          .having((request) => request.request.rowId, 'row', 'p1')
          .having((request) => request.request.columnName, 'column', 'notes'),
    );
  });

  testWidgets('going to an object of the mode hands it to the mode', (tester) async {
    OcptConflictGoToRequest? received;
    await pumpPanel(
      tester,
      testConflictsState(fieldRows: [testFieldRow()]),
      onGoToObject: (request) => received = request,
    );

    await tester.tap(find.text(trOf(tester).conflictActionGoToObject));

    expect(received?.tableName, 'shots');
    expect(received?.rowId, 'shot-1');
    expect(received?.columnName, 'framing');
    expect(received?.mode, OcptWorkspaceMode.shotList);
  });

  testWidgets('a narrow dock holds the cards, in French too, without overflowing', (tester) async {
    await pumpPanel(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(),
          testFieldRow(
            id: 'del',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
            editedValues: const {'phone': '0612'},
          ),
        ],
        journal: [testFieldRow(id: 'j', column: 'lens', kind: OcptSyncConflictKind.fieldJournal)],
      ),
      width: 280,
      locale: const Locale('fr'),
    );

    expect(find.text('Garder'), findsOneWidget);
    expect(find.text('Restaurer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long list stays lazy: only what is in view is built', (tester) async {
    final rows = [
      for (var i = 0; i < 200; i++) testFieldRow(id: 'row-$i', rowId: 'shot-$i', loser: 'lost $i'),
    ];
    await pumpPanel(tester, testConflictsState(fieldRows: rows));

    expect(find.byType(Card).evaluate().length, lessThan(20));
  });
}
