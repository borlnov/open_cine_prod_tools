// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_chip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Run the scenarios of the help of the on-set mode that depend on what happens between the mode
/// deciding to open the help and the dialog being closed: the mode is rebuilt, or the screen
/// changes.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Seed a day with two shots, the first one being shot, with the automatic help on.
  Future<void> seedDay() async {
    await harness.propertiesManager.modeHelpAutomatic.store(true);
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
  }

  /// Wait on the real event loop, for what writes to the preferences.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  testWidgets('what the dialog leaves behind is written even when the mode is rebuilt under it', (
    tester,
  ) async {
    await seedDay();
    await harness.mount(tester);
    await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);
    final tr = harness.trOf(tester);

    // The mode is rebuilt while the dialog, a route above it, stays open.
    await tester.pumpWidget(harness.wrap(harness.modeForTest(key: UniqueKey())));
    await harness.pumpUntil(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    expect(dialog, findsOneWidget);

    await harness.tap(tester, find.byType(Checkbox));
    await harness.tap(tester, find.text(tr.modeHelpSkipAction));
    await settle(tester);

    expect(dialog, findsNothing);
    expect(await harness.propertiesManager.modeHelpAutomatic.loadOrNull(), isFalse);
    expect(await harness.propertiesManager.modeHelpSeenModes.loadOrNull(), {
      OcptWorkspaceMode.onSet,
    });
  });

  testWidgets('a sheet opened between the decision and the opening keeps the help away, unseen', (
    tester,
  ) async {
    await seedDay();
    // The mode answers whether the help may open only once the preferences are read: hold them.
    final gate = Completer<void>();
    harness.preferences.gate = gate;
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    expect(dialog, findsNothing);

    await harness.tap(tester, find.byType(OcptOnSetDayChip));
    expect(find.text(tr.onSetSheetDayTitle), findsOneWidget);

    gate.complete();
    await settle(tester);

    expect(dialog, findsNothing);
    expect(find.text(tr.onSetSheetDayTitle), findsOneWidget);
    expect(await harness.propertiesManager.modeHelpSeenModes.loadOrNull(), isNull);
  });

  testWidgets('the same decision, with nothing in the way, opens it', (tester) async {
    await seedDay();
    final gate = Completer<void>();
    harness.preferences.gate = gate;
    await harness.mount(tester);
    expect(dialog, findsNothing);

    gate.complete();
    await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);

    expect(dialog, findsOneWidget);
  });
}
