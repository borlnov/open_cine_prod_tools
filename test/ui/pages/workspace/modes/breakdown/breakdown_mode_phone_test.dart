// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_category_legend.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_scene_panel.dart';

import 'breakdown_mode_scenarios_test_doubles.dart';

/// Run the tests of the breakdown mode on a phone.
void main() {
  final harness = BreakdownScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("a scene picked in the list shows the script", (tester) async {
    await harness.mount(tester, size: const Size(390, 844));
    final tr = harness.trOf(tester);
    final panel = find.byType(OcptBreakdownScenePanel);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));
    expect(panel, findsOneWidget);

    await harness.tap(
      tester,
      find.descendant(of: panel, matching: find.textContaining("EXT. GARDEN")),
    );

    expect(tester.takeException(), isNull);
    expect(panel, findsNothing);
  });

  testWidgets("a scene heading pressed opens its sheet on the lower half", (tester) async {
    await harness.mount(tester, size: const Size(390, 844));

    await harness.tapQuickly(tester, find.textContaining("EXT. GARDEN"));
    await tester.pumpAndSettle();

    final sheet = find.byKey(const Key("workspace-sheet"));
    expect(sheet, findsOneWidget);
    expect(tester.getSize(sheet).height, lessThan(844 / 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets("the legend leaves the list open", (tester) async {
    final elementId = await harness.seedElement("Teapot");
    await harness.seedTag(
      sceneIndex: 0,
      text: "teapot",
      targetKind: OcptBreakdownTargetKind.element,
      targetId: elementId,
    );
    await harness.mount(tester, size: const Size(390, 844));
    final tr = harness.trOf(tester);
    final panel = find.byType(OcptBreakdownScenePanel);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));

    await harness.tap(
      tester,
      find
          .descendant(of: find.byType(OcptBreakdownCategoryLegend), matching: find.byType(InkWell))
          .last,
    );
    await harness.tap(tester, find.text(tr.breakdownLegendShowAllAction));

    expect(panel, findsOneWidget);
  });
}
