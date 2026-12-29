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
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_value_labels.dart';

import 'ocpt_consistency_test_doubles.dart';

/// A workspace bloc recording the events it is sent, answering what the panel reads of it.
class _RecordingWorkspaceBloc extends Fake implements OcptWorkspaceBloc {
  /// The events the panel sent, oldest first.
  final List<BlocEventForMixin> events = [];

  /// The workspace, on the resources.
  @override
  OcptWorkspaceState get state => const OcptWorkspaceState(
    isLoading: false,
    mode: OcptWorkspaceMode.resources,
    revealRequest: null,
    episodes: [],
    selectedEpisodeId: null,
    phoneModeOrder: OcptWorkspaceMode.values,
  );

  /// Record [event] instead of handling it.
  @override
  void add(BlocEventForMixin event) => events.add(event);
}

/// Run the tests of the `Alerts` tab of the docks and of the schedule's `Consistency` section.
void main() {
  /// Mount the panel of [mode] over [state], [width] wide.
  Future<StubConsistencyBloc> pumpPanel(
    WidgetTester tester,
    OcptConsistencyState state, {
    OcptWorkspaceMode mode = OcptWorkspaceMode.resources,
    double width = 420,
    Locale? locale,
    ValueChanged<OcptConflictGoToRequest>? onGoToObject,
    OcptWorkspaceBloc? workspace,
  }) async {
    final bloc = StubConsistencyBloc();
    addTearDown(bloc.close);
    bloc.seed(state);
    var panel = wrapWithConsistency(
      OcptConsistencyPanel(mode: mode, onGoToObjectRequested: onGoToObject),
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

  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptConsistencyPanel)));

  testWidgets('a duplicate says what it is, who created each row, and what tells them apart', (
    tester,
  ) async {
    await pumpPanel(tester, testConsistencyState(alerts: [testDuplicatePeople]));
    final tr = trOf(tester);

    expect(find.text(tr.consistencyDuplicatePersonTitle(2)), findsOneWidget);
    expect(find.text(tr.consistencySummary(1)), findsOneWidget);
    expect(find.textContaining('Anne Dupont'), findsNWidgets(2));
    expect(find.text('${tr.consistencyRowAddedByYou} · 0612345678'), findsOneWidget);
    expect(find.text('${tr.consistencyRowAddedBy('Julie')} · anne@example.org'), findsOneWidget);
    expect(find.text(tr.consistencyActionView), findsNWidgets(2));
    expect(find.text(tr.consistencyActionDismiss), findsOneWidget);
    expect(find.text(tr.consistencyDismissHint), findsOneWidget);
    // Only roles can be merged.
    expect(find.text(tr.consistencyActionMerge), findsNothing);
  });

  testWidgets('the alerts of a mode are the ones of its own tables only', (tester) async {
    await pumpPanel(tester, testConsistencyState(), mode: OcptWorkspaceMode.budget);
    final tr = trOf(tester);

    final labels = ocptFieldValueLabelsOf(tr, 'en_GB');

    expect(find.text(tr.consistencySummary(1)), findsOneWidget);
    expect(find.text(tr.consistencyDuplicatePersonTitle(2)), findsNothing);
    // The amounts are the ones of the conflicts: in the project's currency.
    expect(
      find.text(
        tr.consistencyContradictionEntry(
          labels.formatMoney(12000, 'USD'),
          labels.formatMoney(8050, 'USD'),
        ),
      ),
      findsOneWidget,
    );
    expect(labels.formatMoney(12000, 'USD'), contains(r'$'));
  });

  testWidgets('a contradiction is one sentence naming the values, with a way to view it', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      testConsistencyState(alerts: [testEntryAlert]),
      mode: OcptWorkspaceMode.budget,
    );
    final tr = trOf(tester);

    final labels = ocptFieldValueLabelsOf(tr, 'en_GB');
    expect(
      find.text(
        tr.consistencyContradictionEntry(
          labels.formatMoney(12000, 'USD'),
          labels.formatMoney(8050, 'USD'),
        ),
      ),
      findsOneWidget,
    );
    expect(find.text(tr.consistencyActionView), findsOneWidget);
    expect(find.text(tr.consistencyActionDismiss), findsNothing);
    expect(find.text(tr.consistencyActionMerge), findsNothing);
  });

  testWidgets('a period that ends first says both dates the way the conflicts show a date', (
    tester,
  ) async {
    await pumpPanel(tester, testConsistencyState(alerts: [testWindowAlert]));
    final tr = trOf(tester);
    final labels = ocptFieldValueLabelsOf(tr, 'en_GB');

    expect(
      find.textContaining(
        tr.consistencyContradictionWindow(
          '',
          labels.formatDate(DateTime.fromMillisecondsSinceEpoch(1773100800 * 1000)),
          labels.formatDate(DateTime.fromMillisecondsSinceEpoch(1772409600 * 1000)),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('roles can be merged, and the card only asks', (tester) async {
    final bloc = await pumpPanel(tester, testConsistencyState(alerts: [testDuplicateRoles]));
    final tr = trOf(tester);

    await tester.tap(find.text(tr.consistencyActionMerge));
    await tester.pump();

    expect(find.text(tr.consistencyMergeTitle), findsNothing);
    final event = bloc.events.single as OcptConsistencyMergeRequestedEvent;
    expect(event.alert, testDuplicateRoles);
  });

  testWidgets('saying it is no duplicate sends the alert to be dismissed', (tester) async {
    final bloc = await pumpPanel(tester, testConsistencyState(alerts: [testDuplicatePeople]));
    final tr = trOf(tester);

    await tester.tap(find.text(tr.consistencyActionDismiss));
    await tester.pump();

    final event = bloc.events.single as OcptConsistencyDismissRequestedEvent;
    expect(event.alert, testDuplicatePeople);
  });

  testWidgets('a read-only preview keeps the cards and withholds what writes', (tester) async {
    await pumpPanel(tester, testConsistencyState(alerts: [testDuplicateRoles], isReadOnly: true));
    final tr = trOf(tester);

    expect(find.text(tr.consistencyDuplicateRoleTitle(2)), findsOneWidget);
    expect(find.text(tr.consistencyActionView), findsNWidgets(2));
    expect(find.text(tr.consistencyActionMerge), findsNothing);
    expect(find.text(tr.consistencyActionDismiss), findsNothing);
    expect(find.text(tr.consistencyDismissHint), findsNothing);
  });

  testWidgets('a project with nothing to check says so', (tester) async {
    await pumpPanel(tester, testConsistencyState(alerts: const []));

    expect(find.text(trOf(tester).consistencyEmpty), findsOneWidget);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('viewing a row selects it through the mode that edits it', (tester) async {
    final requests = <OcptConflictGoToRequest>[];
    await pumpPanel(
      tester,
      testConsistencyState(alerts: [testDuplicatePeople]),
      onGoToObject: requests.add,
    );
    final tr = trOf(tester);

    await tester.tap(find.text(tr.consistencyActionView).last);
    await tester.pump();

    expect(requests.single.tableName, 'people');
    expect(requests.single.rowId, 'p-b');
    expect(requests.single.mode, OcptWorkspaceMode.resources);
  });

  testWidgets('viewing a row of another mode switches to it, landing on the object', (
    tester,
  ) async {
    final workspace = _RecordingWorkspaceBloc();
    final bloc = StubConsistencyBloc()..seed(testConsistencyState(alerts: [testEntryAlert]));
    addTearDown(bloc.close);
    await tester.pumpWidget(
      RepositoryProvider<OcptWorkspaceBloc>.value(
        value: workspace,
        child: wrapWithConsistency(
          const OcptConsistencySection(mode: OcptWorkspaceMode.budget),
          bloc: bloc,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(
      find.text(Tr.of(tester.element(find.byType(OcptConsistencySection))).consistencyActionView),
    );
    await tester.pump();

    final event = workspace.events.single as OcptWorkspaceModeSelectedEvent;
    expect(event.mode, OcptWorkspaceMode.budget);
    expect((event.revealRequest! as OcptObjectRevealRequest).request.rowId, 'e-1');
  });

  testWidgets('many alerts are built lazily', (tester) async {
    final many = [
      for (var i = 0; i < 200; i++)
        testAlert(OcptConsistencyRule.duplicatePerson, [('people', 'x$i'), ('people', 'y$i')]),
    ];
    await pumpPanel(tester, testConsistencyState(alerts: many));

    expect(find.byType(OcptConsistencyDuplicateCard).evaluate().length, lessThan(30));
  });

  testWidgets('the cards fit a narrow dock and a phone width', (tester) async {
    for (final width in [260.0, 360.0]) {
      await pumpPanel(tester, testConsistencyState(alerts: [testDuplicateRoles]), width: width);

      expect(tester.takeException(), isNull, reason: 'width $width');
    }
  });

  testWidgets('both languages read the same cards', (tester) async {
    for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
      await pumpPanel(tester, testConsistencyState(), locale: locale);
      final tr = trOf(tester);

      expect(find.text(tr.consistencySummary(3)), findsOneWidget, reason: '$locale');
      expect(find.text(tr.consistencyDuplicateRoleTitle(2)), findsOneWidget, reason: '$locale');
      expect(find.text(tr.consistencyActionDismiss), findsWidgets, reason: '$locale');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a section draws nothing while the project is not shared', (tester) async {
    final bloc = StubConsistencyBloc()..seed(testConsistencyState(isPaired: false));
    addTearDown(bloc.close);
    await tester.pumpWidget(
      wrapWithConsistency(
        const OcptConsistencySection(mode: OcptWorkspaceMode.schedule),
        bloc: bloc,
      ),
    );
    await tester.pump();

    expect(find.byType(Text), findsNothing);
  });

  testWidgets('the schedule has no section, no rule being about its objects', (tester) async {
    final bloc = StubConsistencyBloc()..seed(testConsistencyState());
    addTearDown(bloc.close);
    await tester.pumpWidget(
      wrapWithConsistency(
        const OcptConsistencySection(mode: OcptWorkspaceMode.schedule),
        bloc: bloc,
      ),
    );
    await tester.pump();

    expect(find.byType(Text), findsNothing);
  });

  testWidgets('a section of a mode a rule is about says it holds nothing without an alert', (
    tester,
  ) async {
    final bloc = StubConsistencyBloc()..seed(testConsistencyState(alerts: const []));
    addTearDown(bloc.close);
    await tester.pumpWidget(
      wrapWithConsistency(const OcptConsistencySection(mode: OcptWorkspaceMode.budget), bloc: bloc),
    );
    await tester.pump();
    final tr = Tr.of(tester.element(find.byType(OcptConsistencySection)));

    expect(find.text(tr.consistencySectionTitle), findsOneWidget);
    expect(find.text(tr.consistencyEmpty), findsOneWidget);
  });
}
