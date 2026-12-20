// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_shot_ops.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_duplicate_alert.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_view.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

import 'on_set_scenarios_test_doubles.dart';

/// Run the scenarios of the shot added during the shoot, which drive the mode from outside through
/// a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day with two shots, the first being shot, mount the mode and open the new shot sheet.
  Future<({String dayId, List<String> shotIds})> openSheet(WidgetTester tester) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.mount(tester, size: const Size(900, 900));
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    // The director's own screen carries the button too: the sheet's one is the last.
    await harness.tap(tester, find.text(tr.onSetNewShotOpen).last);

    return (dayId: dayId, shotIds: shotIds);
  }

  testWidgets("the sheet announces the code and takes over the current shot by default", (
    tester,
  ) async {
    await openSheet(tester);
    final tr = harness.trOf(tester);

    expect(find.byType(OcptOnSetNewShotSheet), findsOneWidget);
    expect(find.text("1/3"), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    expect(find.text(tr.onSetNewShotForLater), findsOneWidget);
    expect(find.text(tr.onSetNewShotNow), findsOneWidget);

    await harness.tap(tester, find.byType(Checkbox));
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
  });

  testWidgets("for later adds the shot, leaves the current shot and opens the new one's sheet", (
    tester,
  ) async {
    final seeded = await openSheet(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetNewShotForLater));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetShotSheet).evaluate().isNotEmpty);

    final added = (await harness.readShots()).where((s) => !seeded.shotIds.contains(s.id)).single;
    expect(added.checkReason, OcptShotCheckReason.addedOnSet);
    expect((await harness.readActiveShots())[seeded.dayId]!.shotId, seeded.shotIds.first);
    expect(find.byType(OcptOnSetNewShotSheet), findsNothing);
    expect(_openedSheetShotId(tester), added.id);
  });

  testWidgets("shoot now adds the shot and makes it the current one", (tester) async {
    final seeded = await openSheet(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetNewShotNow));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetNewShotSheet).evaluate().isEmpty);

    final added = (await harness.readShots()).where((s) => !seeded.shotIds.contains(s.id)).single;
    expect((await harness.readActiveShots())[seeded.dayId]!.shotId, added.id);
    expect(find.byType(OcptOnSetShotSheet), findsOneWidget);
    expect(_openedSheetShotId(tester), added.id);
  });

  for (final role in OcptOnSetRole.values) {
    testWidgets("${role.name}: shoot now is offered only to the roles that designate", (
      tester,
    ) async {
      await harness.propertiesManager.onSetRole.store(role);
      await openSheet(tester);
      final tr = harness.trOf(tester);

      expect(
        find.text(tr.onSetNewShotNow),
        role == OcptOnSetRole.scriptSupervisor || role == OcptOnSetRole.director
            ? findsOneWidget
            : findsNothing,
      );
      expect(find.text(tr.onSetNewShotForLater), findsOneWidget);
    });
  }

  testWidgets("a role that does not designate adds a shot and the current one stays", (
    tester,
  ) async {
    await harness.propertiesManager.onSetRole.store(OcptOnSetRole.cinematographer);
    final seeded = await openSheet(tester);

    await harness.tap(tester, find.text(harness.trOf(tester).onSetNewShotForLater));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetShotSheet).evaluate().isNotEmpty);

    expect((await harness.readShots()).length, seeded.shotIds.length + 1);
    expect((await harness.readActiveShots())[seeded.dayId]!.shotId, seeded.shotIds.first);
  });

  /// Add a shot for later, then one from another device, and wait for the banner. Give the id of
  /// the shot this device added.
  Future<String> raiseDuplicate(
    WidgetTester tester,
    ({String dayId, List<String> shotIds}) seeded,
  ) async {
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetNewShotForLater));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetShotSheet).evaluate().isNotEmpty);
    final ownShotId = _openedSheetShotId(tester)!;
    await harness.tap(
      tester,
      find.descendant(of: find.byType(OcptOnSetShotSheet), matching: find.byIcon(Icons.close)),
    );
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetShotSheet).evaluate().isEmpty);

    await tester.runAsync(() async {
      await OcptOnSetShotOps.createShotOnSet(
        deviceId: () async => "device-b",
        database: harness.database,
        sceneId: (await harness.readShot(seeded.shotIds.first)).sceneId!,
        dayId: seeded.dayId,
        afterShotId: seeded.shotIds.first,
      );
    });
    // A changeset from the other device makes the mode read again; here it is asked to.
    final modeBloc = tester.element(find.byType(OcptOnSetView)).read<OcptOnSetBloc>();
    unawaited(modeBloc.reload({OcptOnSetReloadScope.plan}));
    await harness.pumpUntil(
      tester,
      () => find.byType(OcptOnSetDuplicateBanner).evaluate().isNotEmpty,
    );

    return ownShotId;
  }

  testWidgets("deleting mine asks for a confirmation before deleting", (tester) async {
    final seeded = await openSheet(tester);
    final tr = harness.trOf(tester);
    await raiseDuplicate(tester, seeded);

    expect(find.byType(OcptOnSetDuplicateBanner), findsOneWidget);
    await harness.tap(tester, find.text(tr.onSetDuplicateDeleteMine));
    expect(find.byType(OcptConfirmDialog), findsOneWidget);
    expect((await tester.runAsync(harness.readShots))!.length, 4);

    await harness.tap(tester, find.text(tr.onSetDuplicateDeleteConfirm));
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetDuplicateBanner).evaluate().isEmpty);
    expect((await tester.runAsync(harness.readShots))!.length, 3);
  });

  testWidgets("my shot is kept once it has a take: a notice says why", (tester) async {
    final seeded = await openSheet(tester);
    final tr = harness.trOf(tester);
    final ownShotId = await raiseDuplicate(tester, seeded);
    await tester.runAsync(() => harness.seedTake(seeded.dayId, ownShotId));
    final modeBloc = tester.element(find.byType(OcptOnSetView)).read<OcptOnSetBloc>();
    unawaited(modeBloc.reload({OcptOnSetReloadScope.onSet}));
    await harness.pumpUntil(tester, () => modeBloc.state.takesOf(ownShotId).isNotEmpty);

    await harness.tap(tester, find.text(tr.onSetDuplicateDeleteMine));

    final own = modeBloc.state.plan!.shotsById[ownShotId]!;
    expect(find.byType(OcptConfirmDialog), findsNothing);
    expect(find.text(tr.shotListDeleteRefusedNotice(1, own.code)), findsOneWidget);
    expect((await tester.runAsync(harness.readShots))!.length, 4);
  });
}

/// Get the id of the shot whose sheet is open in the mode pumped by [tester].
String? _openedSheetShotId(WidgetTester tester) =>
    tester.element(find.byType(OcptOnSetView)).read<OcptOnSetShotSheetBloc>().state.openedShotId;
