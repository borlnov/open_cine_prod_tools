// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_live_band.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

import 'on_set_scenarios_test_doubles.dart';

/// A day long past, and two far in the future: the mode opens on the first of the future ones.
final _past = DateTime(2001, 1, 5);

/// The first of the two days far in the future.
final _first = DateTime(2099, 3);

/// The second of the two days far in the future.
final _second = DateTime(2099, 3, 2);

/// Scroll the day sheet until [target] is built and visible.
Future<void> _reveal(WidgetTester tester, Finder target) => tester.scrollUntilVisible(
  target,
  200,
  scrollable: find
      .descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
      .first,
);

/// Run the scenarios of the on-set mode, which drive it from outside through a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("a project with no shooting day says so and sends to the schedule", (tester) async {
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    expect(find.text(tr.onSetNoDayTitle), findsOneWidget);
    expect(find.text(tr.onSetValidateShot), findsNothing);

    final workspaceBloc = tester.element(find.byType(Scaffold)).read<OcptWorkspaceBloc>();
    // The workspace's own first read ends by choosing the screenplay: let it end before the tap.
    await harness.pumpUntil(tester, () => !workspaceBloc.state.isLoading);
    await harness.tap(tester, find.text(tr.onSetOpenSchedule));
    await harness.pumpUntil(tester, () => workspaceBloc.state.mode == OcptWorkspaceMode.schedule);
    expect(workspaceBloc.state.mode, OcptWorkspaceMode.schedule);
  });

  testWidgets("it opens on the next day to come, named by its chip", (tester) async {
    final shotIds = await harness.seedShots(2);
    await harness.seedDayWithShots(_second, shotIds);
    await harness.seedDayWithShots(_first, shotIds);
    await harness.seedDay(_past);
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    // D1 is the long past day: the mode skips it for the first day still to come.
    expect(find.textContaining("${tr.scheduleDayTagPrefix}2 · "), findsOneWidget);
    expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
    // Nothing is designated yet, so nothing can be validated.
    expect(find.text(tr.onSetValidateShot), findsNothing);
  });

  testWidgets("a shot is looked at, made current, validated, undone and redone", (tester) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_first, shotIds);
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    // Look at the first shot through next up.
    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(1));
    expect(find.byType(OcptOnSetShotBanner), findsOneWidget);
    expect(find.text(tr.onSetConsulted), findsOneWidget);
    expect(find.text(tr.onSetNoTake), findsOneWidget);
    expect(await harness.readActiveShots(), isEmpty);

    // Designate it: the whole crew's current shot is written.
    await harness.tap(tester, find.text(tr.onSetMakeCurrent));
    await harness.pumpUntil(tester, () => find.text(tr.onSetValidateShot).evaluate().isNotEmpty);
    expect((await harness.readActiveShots())[dayId]!.shotId, shotIds.first);
    expect(find.text(tr.onSetStatusInProgress), findsOneWidget);
    expect(find.byType(OcptOnSetLiveBand), findsNothing);

    // Validate it: the shot list's own status column changes.
    await harness.tap(tester, find.text(tr.onSetValidateShot));
    await harness.pumpUntil(tester, () => find.text(tr.onSetStatusValidated).evaluate().isNotEmpty);
    expect((await harness.readShot(shotIds.first)).status, OcptShotStatus.shot);
    // The progress gesture moves on to the next shot.
    expect(find.text(tr.onSetProgressGesture(1, 2)), findsOneWidget);

    // Undo the validation, then validate and ask to redo it.
    await harness.tap(tester, find.text(tr.onSetUndoValidation));
    await harness.pumpUntil(tester, () => find.text(tr.onSetValidateShot).evaluate().isNotEmpty);
    expect((await harness.readShot(shotIds.first)).status, OcptShotStatus.toShoot);

    await harness.tap(tester, find.text(tr.onSetValidateShot));
    await harness.pumpUntil(tester, () => find.text(tr.onSetRedoShot).evaluate().length > 1);
    await harness.tap(tester, find.widgetWithText(OutlinedButton, tr.onSetRedoShot));
    await harness.pumpUntil(tester, () => find.text(tr.onSetStatusValidated).evaluate().isEmpty);
    expect((await harness.readShot(shotIds.first)).status, OcptShotStatus.retake);
  });

  testWidgets("the progress gesture designates the next shot of the day", (tester) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_first, shotIds);
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(1));
    await harness.tap(tester, find.text(tr.onSetMakeCurrent));
    await harness.pumpUntil(tester, () => find.text(tr.onSetValidateShot).evaluate().isNotEmpty);
    await harness.tap(tester, find.text(tr.onSetValidateShot));
    await harness.pumpUntil(
      tester,
      () => find.text(tr.onSetProgressGesture(1, 2)).evaluate().isNotEmpty,
    );

    await harness.tap(tester, find.text(tr.onSetProgressGesture(1, 2)));
    await harness.pumpUntil(
      tester,
      () => find.text(tr.onSetProgressGesture(1, 2)).evaluate().isEmpty,
    );

    expect((await harness.readActiveShots())[dayId]!.shotId, shotIds.last);
    expect(find.text(tr.onSetValidateShot), findsOneWidget);
  });

  testWidgets("another shot is looked at over the live one, and the live band brings back", (
    tester,
  ) async {
    final shotIds = await harness.seedShots(2);
    await harness.seedDayWithShots(_first, shotIds);
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(1));
    await harness.tap(tester, find.text(tr.onSetMakeCurrent));
    await harness.pumpUntil(tester, () => find.text(tr.onSetValidateShot).evaluate().isNotEmpty);

    // Consult the second shot.
    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.byType(OcptOnSetRowFrame).last);
    final shots = await harness.readShots();
    final liveCode = ocptShotCodeLabelOf(tr, shots.first);
    expect(find.text(tr.onSetLiveBand(liveCode)), findsOneWidget);
    expect(find.text(tr.onSetConsulted), findsOneWidget);
    expect(find.text(tr.onSetMakeCurrent), findsOneWidget);
    // Nothing of the viewed shot is validated from here.
    expect(find.text(tr.onSetValidateShot), findsNothing);

    await harness.tap(tester, find.text(tr.onSetLiveBand(liveCode)));
    expect(find.byType(OcptOnSetLiveBand), findsNothing);
    expect(find.text(tr.onSetValidateShot), findsOneWidget);
  });

  testWidgets("the day sheet changes the day followed and stores the text size", (tester) async {
    final shotIds = await harness.seedShots(1);
    await harness.seedDayWithShots(_first, shotIds);
    await harness.seedDayWithShots(_second, shotIds);
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.textContaining("${tr.scheduleDayTagPrefix}1 · "));
    expect(find.text(tr.onSetSheetDayTitle), findsOneWidget);
    await harness.tap(
      tester,
      find.textContaining("${tr.scheduleDayTagPrefix}2 · ", findRichText: true),
    );
    // Picking a day closes the sheet and the chip now names the new day.
    expect(find.text(tr.onSetSheetDayTitle), findsNothing);
    await harness.tap(tester, find.textContaining("${tr.scheduleDayTagPrefix}2 · "));
    await _reveal(tester, find.text(tr.onSetTextSizeLarge));
    await harness.tap(tester, find.text(tr.onSetTextSizeLarge));
    await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

    expect(find.text(tr.onSetSheetDayTitle), findsNothing);
    expect(await harness.propertiesManager.onSetTextSize.loadOrNull(), OcptOnSetTextSize.large);
  });

  testWidgets("on an area narrower than 720 the phone column stays centred and narrow", (
    tester,
  ) async {
    final shotIds = await harness.seedShots(1);
    await harness.seedDayWithShots(_first, shotIds);
    await harness.mount(tester, size: const Size(700, 1000));

    final bar = tester.getRect(find.byType(OcptOnSetBottomBar));
    expect(bar.width, lessThanOrEqualTo(480));
    expect(bar.center.dx, closeTo(350, 1));
  });
}
