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
  final sheet = find.byKey(const Key("workspace-sheet"));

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

  testWidgets("a shot pressed opens a half sheet, which the next one updates in place", (
    tester,
  ) async {
    await harness.seedShots(2);
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);

    await harness.tapRow(tester, 0);
    final top = tester.getTopLeft(sheet).dy;
    expect(harness.inspectorHeader(tr, "1/1"), findsOneWidget);
    // Half of the row under the toolbar.
    expect(tester.getSize(sheet).height, lessThan(phone.height / 2));

    await harness.tapRow(tester, 1);

    expect(harness.inspectorHeader(tr, "1/2"), findsOneWidget);
    expect(tester.getTopLeft(sheet).dy, top);
    expect(tester.takeException(), isNull);
  });

  testWidgets("what was typed in the sheet is saved when it is dragged shut", (tester) async {
    await harness.seedShots(1);
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tapRow(tester, 0);
    await harness.scrollInspectorTo(tester, harness.inspectorField(tr.shotListColumnFraming));
    await harness.typeIntoInspector(tester, tr.shotListColumnFraming, "Wide shot");
    await tester.pumpAndSettle();

    await tester.fling(find.byKey(const Key("workspace-sheet-handle")), const Offset(0, 600), 2000);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    await harness.unmount(tester);

    expect((await harness.readShotList()).sequences.first.shots.single.framing, "Wide shot");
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
