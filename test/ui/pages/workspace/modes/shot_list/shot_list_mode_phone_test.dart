// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_inspector_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';

import 'shot_list_mode_scenarios_test_doubles.dart';

/// Run the tests of the shot list mode on a phone.
void main() {
  final harness = ShotListScenarioHarness();
  // The table's own trailing controls overflow the test font on a narrower phone.
  const phone = Size(600, 960);
  final panel = find.byType(OcptShotListSequencePanel);

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Tap [target] and settle.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Open the list drawer from the toolbar.
  Future<void> openList(WidgetTester tester) =>
      tap(tester, find.byTooltip(harness.trOf(tester).workspaceToggleLeftDockTooltip));

  testWidgets("a sequence picked in the list shows its table", (tester) async {
    await harness.mount(tester, size: phone);
    await openList(tester);

    await tap(tester, harness.sequenceEntry("EXT. GARDEN - NIGHT"));

    expect(tester.takeException(), isNull);
    expect(panel, findsNothing);
  });

  testWidgets("a shot picked in the list shows its inspector", (tester) async {
    await harness.seedShots(2);
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await openList(tester);

    await tap(tester, find.descendant(of: panel, matching: find.text("1/2")));

    expect(panel, findsNothing);
    expect(find.byType(OcptShotListInspectorDock), findsOneWidget);
    expect(harness.inspectorHeader(tr, "1/2"), findsOneWidget);
  });

  testWidgets("a shot created from the list shows its inspector", (tester) async {
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await openList(tester);

    await tap(tester, find.descendant(of: panel, matching: find.text(tr.shotListAddAction)));
    await tap(tester, find.byKey(const ValueKey("shot-list-add-shot-entry")));

    expect(panel, findsNothing);
    expect(find.byType(OcptShotListInspectorDock), findsOneWidget);
    expect((await harness.readShotList()).sequences.first.shotCount, 1);
  });

  testWidgets("the centre header offers no view switch when the table is the only view", (
    tester,
  ) async {
    await harness.mount(tester, size: phone);

    expect(find.byType(OcptViewSwitch<OcptShotListCentreView>), findsNothing);
  });

  testWidgets("a wide window keeps the view switch", (tester) async {
    await harness.mount(tester);

    expect(find.byType(OcptViewSwitch<OcptShotListCentreView>), findsOneWidget);
  });
}
