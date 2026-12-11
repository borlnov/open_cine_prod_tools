// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_sheet.dart';

import 'on_set_scenarios_test_doubles.dart';

/// Run the scenarios of the shot sheet, which drive the on-set mode from outside through a real
/// project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("a planned shot opens its sheet from the banner, with nothing to complete", (
    tester,
  ) async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.mount(tester, size: const Size(900, 900));
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.byType(OcptOnSetShotBanner));

    expect(find.byType(OcptOnSetShotSheet), findsOneWidget);
    expect(find.text(tr.shotListNeedsCheckMarkAsCompleteAction), findsNothing);
    await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
    expect(find.byType(OcptOnSetShotSheet), findsNothing);
  });

  testWidgets("a shot added on set opens its sheet, where it is completed", (tester) async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.mount(tester, size: const Size(900, 900));
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.text(tr.onSetNewShotOpen));
    await harness.tap(tester, find.text(tr.onSetNewShotNow));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await harness.pumpUntil(
      tester,
      () => find.text(tr.shotListNeedsCheckMarkAsCompleteAction).evaluate().isNotEmpty,
    );

    expect(find.text(tr.onSetNewShotNow), findsNothing);
    expect(find.text(tr.shotListNeedsCheckMarkAsCompleteAction), findsOneWidget);
    await harness.tap(tester, find.text(tr.shotListNeedsCheckMarkAsCompleteAction));
    await harness.pumpUntil(
      tester,
      () => find.text(tr.shotListNeedsCheckMarkAsCompleteAction).evaluate().isEmpty,
    );

    final shots = (await tester.runAsync(harness.readShots))!;
    expect(shots.where((shot) => shot.checkReason == OcptShotCheckReason.addedOnSet), isEmpty);
    expect(shots.where((shot) => shot.needsCheck), isEmpty);
  });
}
