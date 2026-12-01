// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_right_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_right_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_right_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_right_dock.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

import 'ocpt_consistency_test_doubles.dart';

/// What a test of a dock reads: the `Alerts` tab of the four docks that gain one, shown only while
/// the project is shared, with a neutral count that no conflict count shares.
void main() {
  /// Mount [dock] over [state], [width] wide.
  Future<void> pump(
    WidgetTester tester,
    Widget dock,
    OcptConsistencyState state, {
    double width = 360,
  }) async {
    final bloc = StubConsistencyBloc();
    addTearDown(bloc.close);
    bloc.seed(state);
    await tester.pumpWidget(wrapWithConsistency(dock, bloc: bloc, width: width));
    await tester.pump();
  }

  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptRightDockTabLabel).first));

  final docks = <String, Widget Function(Object tab)>{
    'resources': (tab) => OcptResourcesRightDock(
      activeTab: tab as OcptResourcesRightDockTab,
      versionsChild: const Text('versions body'),
      alertsChild: const Text('alerts body'),
      conflictsChild: const Text('conflicts body'),
      onTabSelected: (_) {},
      onClose: () {},
    ),
    'breakdown': (tab) => OcptBreakdownRightDock(
      activeTab: tab as OcptBreakdownRightDockTab,
      inspectorChild: const Text('inspector body'),
      versionsChild: const Text('versions body'),
      alertsChild: const Text('alerts body'),
      conflictsChild: const Text('conflicts body'),
      onTabSelected: (_) {},
      onClose: () {},
    ),
    'shot list': (tab) => OcptShotListRightDock(
      activeTab: tab as OcptShotListRightDockTab,
      inspectorChild: const Text('inspector body'),
      metadataChild: const Text('metadata body'),
      versionsChild: const Text('versions body'),
      alertsChild: const Text('alerts body'),
      conflictsChild: const Text('conflicts body'),
      onTabSelected: (_) {},
      onClose: () {},
    ),
    'budget': (tab) => OcptBudgetRightDock(
      activeTab: tab as OcptBudgetRightDockTab,
      availableTabs: OcptBudgetRightDockTab.values,
      inspectorChild: const Text('inspector body'),
      versionsChild: const Text('versions body'),
      alertsChild: const Text('alerts body'),
      conflictsChild: const Text('conflicts body'),
      helpChild: const Text('help body'),
      onTabSelected: (_) {},
      onClose: () {},
    ),
  };
  final alertTabs = <String, Object>{
    'resources': OcptResourcesRightDockTab.alerts,
    'breakdown': OcptBreakdownRightDockTab.alerts,
    'shot list': OcptShotListRightDockTab.alerts,
    'budget': OcptBudgetRightDockTab.alerts,
  };

  // The modes some rule can raise an alert in: the other docks never offer the tab.
  const withTab = {'resources', 'budget'};

  for (final name in docks.keys.where((name) => !withTab.contains(name))) {
    testWidgets('the $name dock has no Alerts tab, no rule being about its objects', (
      tester,
    ) async {
      await pump(tester, docks[name]!(alertTabs[name]!), testConsistencyState());

      expect(find.text(trOf(tester).consistencyDockTabLabel), findsNothing);
      expect(find.text('alerts body'), findsNothing);
    });
  }

  for (final name in withTab) {
    final buildDock = docks[name]!;
    testWidgets('the $name dock offers the Alerts tab while the project is shared', (tester) async {
      await pump(tester, buildDock(alertTabs[name]!), testConsistencyState());

      expect(find.text(trOf(tester).consistencyDockTabLabel), findsOneWidget);
      expect(find.text('alerts body'), findsOneWidget);
    });

    testWidgets('the $name dock has no Alerts tab for a project that is not shared', (
      tester,
    ) async {
      await pump(tester, buildDock(alertTabs[name]!), testConsistencyState(isPaired: false));

      expect(find.text(trOf(tester).consistencyDockTabLabel), findsNothing);
      // A tab remembered from a shared project falls back to one that exists.
      expect(find.text('alerts body'), findsNothing);
      expect(
        find.text('versions body').evaluate().length + find.text('help body').evaluate().length,
        1,
      );
    });

    testWidgets('the $name dock fits a narrow width with the Alerts tab', (tester) async {
      await pump(tester, buildDock(alertTabs[name]!), testConsistencyState(), width: 240);

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the count of the Alerts tab is neutral and counts the mode alerts only', (
    tester,
  ) async {
    await pump(
      tester,
      docks['resources']!(OcptResourcesRightDockTab.versions),
      testConsistencyState(),
    );

    // Three alerts are about resources (the people, the roles and a period), one about the budget.
    final badge = find.descendant(
      of: find.byType(OcptRightDockTabLabel).first,
      matching: find.text('3'),
    );
    expect(badge, findsOneWidget);
    final decoration =
        tester
                .widget<Container>(find.ancestor(of: badge, matching: find.byType(Container)).first)
                .decoration!
            as BoxDecoration;
    final theme = Theme.of(tester.element(badge));
    expect(decoration.color, theme.colorScheme.surfaceContainerHighest);
  });
}
