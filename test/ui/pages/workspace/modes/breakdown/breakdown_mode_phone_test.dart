// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
}
