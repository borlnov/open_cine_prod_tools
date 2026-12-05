// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_texts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// A router manager closing the dialog of the test's own navigator, which `wrapWithConflicts`
/// does not expose: the first route of the app it builds.
class _PoppingRouterManager extends OcptRouterManager {
  /// The context of the widget the tests mounted, whose navigator is the app's.
  BuildContext? context;

  /// Close the topmost dialog with [result].
  @override
  void pop<Y extends Object?>([Y? result]) => Navigator.of(context!).pop(result);
}

/// Run the tests of the cards of conflicts about fields and rows, and of the seams a mode mounts.
void main() {
  late _PoppingRouterManager routerManager;

  setUpAll(() => OcptGlobalManager.instance);

  setUp(() async {
    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    routerManager = _PoppingRouterManager();
    managers.registerSingleton<OcptRouterManager>(routerManager);
  });

  /// Mount the card [card] of [state] over a stub bloc, [width] wide.
  Future<StubConflictsBloc> pumpCard(
    WidgetTester tester,
    OcptConflictsState state, {
    double width = 420,
    Locale locale = const Locale('en', 'GB'),
  }) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(state);
    await tester.pumpWidget(
      wrapWithConflicts(
        _Cards(state: state),
        bloc: bloc,
        width: width,
        locale: locale,
      ),
    );
    await tester.pump();
    routerManager.context = tester.element(find.byType(_Cards));

    return bloc;
  }

  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(_Cards)));

  testWidgets('a long text shows the version in place, the one set aside and the place', (
    tester,
  ) async {
    await pumpCard(tester, testConflictsState(fieldRows: [testFieldRow()]));

    final tr = trOf(tester);
    expect(find.text('Shot list › Sc. 12 › Shot 12/1 › Framing & composition'), findsOneWidget);
    expect(find.text('Fixed shot on the window.'), findsOneWidget);
    expect(find.text('Slow track towards Marc.'), findsOneWidget);
    expect(
      find.text(
        tr.conflictVersionAuthorship(
          tr.conflictKeptLabel,
          'Julie',
          tr.homeRelativeTimeMinutesAgo(3),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        tr.conflictVersionAuthorship(
          tr.conflictLostLabel,
          tr.conflictYouLabel,
          tr.homeRelativeTimeMinutesAgo(3),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('keeping, taking the other and going to the object send their request', (
    tester,
  ) async {
    final bloc = await pumpCard(tester, testConflictsState(fieldRows: [testFieldRow()]));
    final tr = trOf(tester);

    await tester.tap(find.text(tr.conflictActionKeep));
    await tester.tap(find.text(tr.conflictActionTakeOther));
    await tester.pump();

    final sent = bloc.events.whereType<OcptConflictsResolveFieldRequestedEvent>().toList();
    expect(
      [for (final event in sent) event.choice],
      [OcptConflictChoice.keep, OcptConflictChoice.takeOther],
    );
    expect(sent.last.takenConflictId, 'field-1');
  });

  testWidgets('a read-only preview withholds every action that writes', (tester) async {
    await pumpCard(tester, testConflictsState(fieldRows: [testFieldRow()], isReadOnly: true));
    final tr = trOf(tester);

    expect(find.text(tr.conflictActionKeep), findsNothing);
    expect(find.text(tr.conflictActionTakeOther), findsNothing);
    expect(find.text(tr.conflictActionEdit), findsNothing);
  });

  testWidgets('a device nobody named is told by its unnamed label', (tester) async {
    await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [testFieldRow(winnerDeviceId: 'device-without-name-a3f')],
        names: const {},
      ),
    );

    final tr = trOf(tester);
    expect(
      find.text(
        tr.conflictVersionAuthorship(
          tr.conflictKeptLabel,
          '${tr.deviceUnnamedLabel} · a3f',
          tr.homeRelativeTimeMinutesAgo(3),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a chain of values set aside is listed, each with its own take', (tester) async {
    final bloc = await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(id: 'a', loser: 'First lost.', minutesAgo: 6),
          testFieldRow(id: 'b', loser: 'Second lost.', minutesAgo: 4),
          testFieldRow(id: 'c', loser: 'Third lost.', minutesAgo: 2),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.text('Third lost.'), findsOneWidget);
    expect(find.text('Second lost.'), findsOneWidget);
    expect(find.text('First lost.'), findsOneWidget);
    expect(find.text(tr.conflictActionTakeOther), findsNothing);
    expect(find.text(tr.conflictActionTakeVersion), findsNWidgets(3));

    await tester.tap(find.text(tr.conflictActionTakeVersion).at(1));
    final sent = bloc.events.single as OcptConflictsResolveFieldRequestedEvent;
    expect(sent.takenConflictId, 'b');
  });

  testWidgets('a card reopened by decisions made apart lists three candidates', (tester) async {
    final first = testFieldDecision();
    final second = testFieldDecision(deviceId: 'device-own', outcome: 'My own words.');
    final third = testFieldDecision(deviceId: 'device-lea', outcome: 'Lea wrote this.');
    final bloc = await pumpCard(
      tester,
      testConflictsState(
        names: const {'device-julie': 'Julie', 'device-lea': 'Léa'},
        fieldRows: [
          testFieldRow(decisions: [first, second, third]),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.textContaining('Julie'), findsWidgets);
    expect(find.text('Fixed shot on the window.'), findsOneWidget);
    expect(find.text('My own words.'), findsOneWidget);
    expect(find.text('Lea wrote this.'), findsOneWidget);
    expect(find.text(tr.conflictActionTakeVersion), findsNWidgets(2));
    expect(find.text(tr.conflictActionKeep), findsOneWidget);

    await tester.tap(find.text(tr.conflictActionTakeVersion).first);
    final sent = bloc.events.single as OcptConflictsResolveFieldRequestedEvent;
    expect(sent.takenDecisionId, isNotNull);
  });

  testWidgets('the edit dialog starts from the value in place and sends what was written', (
    tester,
  ) async {
    final bloc = await pumpCard(
      tester,
      testConflictsState(fieldRows: [testFieldRow()]),
      width: 1000,
    );
    final tr = trOf(tester);

    await tester.tap(find.text(tr.conflictActionEdit));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller?.text, 'Fixed shot on the window.');
    await tester.tap(find.text(tr.conflictEditCopyToResult).last);
    await tester.pump();
    expect(tester.widget<TextField>(field).controller?.text, 'Slow track towards Marc.');
    await tester.enterText(field, 'Slow track on the window.');
    await tester.tap(find.text(tr.conflictEditSave));
    await tester.pumpAndSettle();

    final sent = bloc.events.single as OcptConflictsResolveFieldRequestedEvent;
    expect(sent.choice, OcptConflictChoice.edit);
    expect(sent.editedValue, 'Slow track on the window.');
  });

  testWidgets('the edit dialog stacks the two versions on a narrow screen', (tester) async {
    await pumpCard(tester, testConflictsState(fieldRows: [testFieldRow()]), width: 400);
    final tr = trOf(tester);
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.tap(find.text(tr.conflictActionEdit));
    await tester.pumpAndSettle();

    final copies = find.text(tr.conflictEditCopyToResult);
    expect(copies, findsNWidgets(2));
    expect(tester.getTopLeft(copies.first).dy, lessThan(tester.getTopLeft(copies.last).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an edit that met a delete says who deleted, with the edited values labelled', (
    tester,
  ) async {
    final bloc = await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
            editedValues: const {'phone': '06 12 34 56 78', 'notes': 'Weekends only.'},
          ),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.text('Resources › Paul Renaud'), findsOneWidget);
    expect(find.text('Julie deleted this person while you were editing it.'), findsOneWidget);
    expect(find.textContaining('Phone: 06 12 34 56 78'), findsOneWidget);
    expect(find.textContaining('Notes: Weekends only.'), findsOneWidget);

    await tester.tap(find.text(tr.conflictActionRestore));
    await tester.tap(find.text(tr.conflictActionLeaveDeleted));
    expect(
      [
        for (final event in bloc.events.whereType<OcptConflictsResolveFieldRequestedEvent>())
          event.choice,
      ],
      [OcptConflictChoice.restore, OcptConflictChoice.leaveDeleted],
    );
  });

  testWidgets('the sentence of a delete follows who is who', (tester) async {
    await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
            winnerDeviceId: 'device-own',
            loserDeviceId: 'device-julie',
          ),
          testFieldRow(
            id: 'del-2',
            table: 'people',
            rowId: 'p2',
            kind: OcptSyncConflictKind.editVersusDelete,
            loserDeviceId: 'device-lea',
          ),
        ],
        names: const {'device-julie': 'Julie', 'device-lea': 'Léa'},
      ),
    );

    expect(find.text('You deleted this person while Julie was editing it.'), findsOneWidget);
    expect(find.text('Julie deleted this person while Léa was editing it.'), findsOneWidget);
  });

  testWidgets('the sentence of a delete names the kind with its gender in French', (tester) async {
    await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
          ),
          testFieldRow(id: 'del-2', kind: OcptSyncConflictKind.editVersusDelete),
          testFieldRow(
            id: 'del-3',
            table: 'elements',
            rowId: 'e1',
            kind: OcptSyncConflictKind.editVersusDelete,
          ),
        ],
      ),
      locale: const Locale('fr'),
    );

    expect(find.textContaining('cette personne'), findsOneWidget);
    expect(find.textContaining('ce plan'), findsOneWidget);
    expect(find.textContaining('cet élément'), findsOneWidget);
  });

  testWidgets('the work done inside a deleted object is told in words, and opens on its places', (
    tester,
  ) async {
    await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
            loserDeviceId: 'device-julie',
            editedValues: const {'phone': '0612'},
            workRows: const ['shots/shot-1', 'shots/shot-2', 'sets/set-1'],
          ),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.text('Julie was adding or changing 1 set and 2 shots in it.'), findsOneWidget);
    expect(find.textContaining('Shot 12/1'), findsNothing);

    await tester.tap(find.text(tr.conflictWorkShowWhere));
    await tester.pump();

    expect(find.textContaining('Shot 12/1'), findsOneWidget);
    await tester.tap(find.text(tr.conflictWorkHideWhere));
    await tester.pump();
    expect(find.textContaining('Shot 12/1'), findsNothing);
    // What the work lists is never shown as an edited value.
    expect(find.textContaining('@work'), findsNothing);
    expect(find.textContaining('Phone: 0612'), findsOneWidget);
  });

  testWidgets('the work of this person inside what another deleted is told as theirs', (
    tester,
  ) async {
    await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
            workRows: const ['shots/shot-1'],
          ),
        ],
      ),
      locale: const Locale('fr'),
    );

    expect(find.text('Vous y ajoutiez ou modifiiez 1 plan.'), findsOneWidget);
  });

  testWidgets('a deleted scene offers only Leave deleted, and says where its shots went', (
    tester,
  ) async {
    final bloc = await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'scenes',
            rowId: 'scene-1',
            kind: OcptSyncConflictKind.editVersusDelete,
            mode: OcptWorkspaceMode.screenplay,
            loserDeviceId: 'device-julie',
            workRows: const ['shots/shot-1', 'shots/shot-2'],
          ),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.text(tr.conflictActionRestore), findsNothing);
    expect(find.text(tr.conflictDeletedSceneNote), findsOneWidget);
    expect(
      find.text(tr.conflictDeletedSceneShotsNote(tr.shotListOrphanSequenceTitle, 'Shot list')),
      findsOneWidget,
    );
    expect(find.text('Julie was adding or changing 2 shots in it.'), findsOneWidget);

    await tester.tap(find.text(tr.conflictActionLeaveDeleted));
    expect(
      bloc.events.whereType<OcptConflictsResolveFieldRequestedEvent>().single.choice,
      OcptConflictChoice.leaveDeleted,
    );
  });

  testWidgets('a deleted scene with work other than shots says nothing of the shots', (
    tester,
  ) async {
    await pumpCard(
      tester,
      testConflictsState(
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'scenes',
            rowId: 'scene-1',
            kind: OcptSyncConflictKind.editVersusDelete,
            mode: OcptWorkspaceMode.screenplay,
            workRows: const ['breakdown_tags/t-1'],
          ),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.text(tr.conflictDeletedSceneNote), findsOneWidget);
    expect(find.textContaining(tr.shotListOrphanSequenceTitle), findsNothing);
  });

  testWidgets('a read-only preview keeps the work readable and withholds Leave deleted', (
    tester,
  ) async {
    await pumpCard(
      tester,
      testConflictsState(
        isReadOnly: true,
        fieldRows: [
          testFieldRow(
            id: 'del-1',
            table: 'people',
            rowId: 'p1',
            kind: OcptSyncConflictKind.editVersusDelete,
            workRows: const ['shots/shot-1'],
          ),
        ],
      ),
    );
    final tr = trOf(tester);

    expect(find.textContaining('adding or changing 1 shot'), findsOneWidget);
    expect(find.text(tr.conflictActionLeaveDeleted), findsNothing);
    expect(find.text(tr.conflictActionRestore), findsNothing);
  });

  testWidgets('the versions of a value are set in the ordinary text style', (tester) async {
    await pumpCard(tester, testConflictsState(fieldRows: [testFieldRow()]));

    final text = tester.widget<Text>(find.text('Fixed shot on the window.'));

    expect(text.style?.fontFamily, isNot(ocpt_theme.ocptMonospaceFontFamily));
  });

  testWidgets('the cards read in French, with a sequence for a scene', (tester) async {
    await pumpCard(
      tester,
      testConflictsState(fieldRows: [testFieldRow()]),
      locale: const Locale('fr'),
    );
    final tr = trOf(tester);

    expect(find.textContaining('Séq. 12'), findsOneWidget);
    expect(find.text(tr.conflictActionKeep), findsOneWidget);
    expect(find.text('Garder'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the inspector group is an amber box with the same cards, or nothing', (
    tester,
  ) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(
      testConflictsState(
        fieldRows: [
          testFieldRow(),
          testFieldRow(id: 'other', column: 'sound'),
        ],
      ),
    );
    await tester.pumpWidget(
      wrapWithConflicts(
        const SingleChildScrollView(
          child: Column(
            children: [
              OcptConflictInspectorGroup(tableName: 'shots', rowId: 'shot-1'),
              OcptConflictInspectorGroup(tableName: 'shots', rowId: 'shot-9'),
              OcptConflictInspectorGroup(tableName: 'shots', rowId: 'shot-1', columnName: 'sound'),
            ],
          ),
        ),
        bloc: bloc,
      ),
    );
    await tester.pump();

    expect(find.text('2 conflicts on this object'), findsOneWidget);
    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(find.text('Framing & composition'), findsOneWidget);
    expect(find.text('Sound'), findsNWidgets(2));
    expect(find.textContaining('›'), findsNothing);
  });

  testWidgets('the row mark is a dot with a count in its tooltip, or nothing', (tester) async {
    final bloc = StubConflictsBloc();
    addTearDown(bloc.close);
    bloc.seed(testConflictsState(fieldRows: [testFieldRow()]));
    await tester.pumpWidget(
      wrapWithConflicts(
        const Column(
          children: [
            OcptConflictRowMark(tableName: 'shots', rowId: 'shot-1'),
            OcptConflictRowMark(tableName: 'shots', rowId: 'shot-1', columnName: 'sound'),
            OcptConflictRowMark(tableName: 'shots', rowId: 'shot-2'),
          ],
        ),
        bloc: bloc,
      ),
    );
    await tester.pump();

    expect(find.byType(Tooltip), findsOneWidget);
    expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, '1 open conflict');
  });
}

/// Mount every open field card of the state of the tests as the `Conflicts` tab does.
class _Cards extends StatelessWidget {
  /// The conflicts the cards belong to.
  final OcptConflictsState state;

  /// Class constructor
  const _Cards({required this.state});

  /// Build the cards as a [ListView].
  @override
  Widget build(BuildContext context) {
    final texts = OcptConflictFieldTexts(
      tr: Tr.of(context),
      state: state,
      localeName: Localizations.localeOf(context).toString(),
    );

    return ListView(
      children: [
        for (final card in state.openFieldCards)
          OcptConflictFieldWiredCard(card: card, state: state, texts: texts),
      ],
    );
  }
}
