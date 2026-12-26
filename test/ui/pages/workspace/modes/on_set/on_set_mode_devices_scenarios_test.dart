// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// Narrow [finder] to what the open sheet holds: the shot area stays under it with its buttons.
Finder _inSheet(Finder finder) =>
    find.descendant(of: find.byType(OcptOnSetSheetFrame), matching: finder);

/// The first of the days far in the future: the mode opens on it.
final _day = DateTime(2099, 3);

/// Run the scenarios of the recording devices in the on-set mode, which drive it from outside
/// through a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day with a current shot holding [takeCount] takes and mount the mode.
  Future<void> openWithTakes(
    WidgetTester tester, {
    required int takeCount,
    bool hasSound = false,
  }) async {
    final shotIds = await harness.seedShots(1);
    // Most scenarios are about the cameras: the shot is then shot without sound.
    await (harness.database.update(harness.database.ocptShotsTable)
          ..where((table) => table.id.equals(shotIds.first)))
        .write(OcptShotsTableCompanion(isMos: Value(!hasSound)));
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    for (var index = 0; index < takeCount; index++) {
      await harness.seedTake(dayId, shotIds.first);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    }
    await harness.mount(tester);
  }

  /// Read the recording devices back from the database.
  Future<OcptOnSetMedia> readMedia() =>
      harness.projectsManager.onSetMediaService.loadMedia(database: harness.database).valueOrFail;

  /// Tap [target], then let the real database answer until [isDone] holds.
  Future<void> tapUntil(WidgetTester tester, Finder target, Future<bool> Function() isDone) async {
    await tester.tap(target);
    for (var attempt = 0; attempt < 300; attempt++) {
      await tester.pump();
      final done = await tester.runAsync(isDone);
      if (done ?? false) {
        break;
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();
  }

  /// Open the sheet of the devices through the line of the take screen.
  Future<Tr> openSheet(WidgetTester tester) async {
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byType(OcptOnSetDevicesLine));

    return tr;
  }

  testWidgets("the line of the devices says what is to check, and opens the sheet", (tester) async {
    await openWithTakes(tester, takeCount: 2);
    final tr = harness.trOf(tester);

    // The line speaks of the take on screen alone: the earlier one is not counted.
    expect(find.text(tr.onSetDevicesLineToVerify(1)), findsOneWidget);

    await harness.tap(tester, find.byType(OcptOnSetDevicesLine));

    expect(find.text(tr.onSetDevicesTitle(2)), findsOneWidget);
    expect(find.text(tr.onSetCameraName('A')), findsOneWidget);
    expect(find.text(tr.onSetReelName('A001')), findsOneWidget);
    expect(find.text('C002'), findsNothing);
    expect(find.text('C002 ?'), findsOneWidget);
  });

  testWidgets("verifying the last take verifies the earlier ones, and Undo takes it back", (
    tester,
  ) async {
    await openWithTakes(tester, takeCount: 2);
    final tr = await openSheet(tester);

    await tapUntil(
      tester,
      find.byTooltip(tr.onSetFileNumberLockTooltip),
      () async => (await readMedia()).lines.every((line) => line.isVerified),
    );

    expect(find.text(tr.onSetVerificationReport(1)), findsOneWidget);
    expect(find.byTooltip(tr.onSetFileNumberUnlockTooltip), findsOneWidget);

    await tapUntil(
      tester,
      find.text(tr.onSetVerificationUndo),
      () async => (await readMedia()).lines.every((line) => !line.isVerified),
    );
    expect(find.text(tr.onSetVerificationReport(1)), findsNothing);

    // Un-verifying a line touches that line only.
    await tapUntil(
      tester,
      find.byTooltip(tr.onSetFileNumberLockTooltip),
      () async => (await readMedia()).lines.every((line) => line.isVerified),
    );
    await tapUntil(
      tester,
      find.byTooltip(tr.onSetFileNumberUnlockTooltip),
      () async => (await readMedia()).lines.where((line) => line.isVerified).length == 1,
    );
  });

  testWidgets("a device opinion is its own and leaves the verdict of the take alone", (
    tester,
  ) async {
    await openWithTakes(tester, takeCount: 1);
    final tr = await openSheet(tester);

    await tapUntil(
      tester,
      _inSheet(find.widgetWithText(OutlinedButton, tr.onSetVerdictNoGood)),
      () async => (await readMedia()).lines.single.verdict == OcptTakeVerdict.noGood,
    );
    expect((await harness.readTakes()).single.verdict, OcptTakeVerdict.undecided);

    // A second tap on the lit opinion clears it.
    await tapUntil(
      tester,
      _inSheet(find.widgetWithText(FilledButton, tr.onSetVerdictNoGood)),
      () async => (await readMedia()).lines.single.verdict == OcptTakeVerdict.undecided,
    );
  });

  testWidgets("a camera is declared with the next free letter, then given a new reel", (
    tester,
  ) async {
    await openWithTakes(tester, takeCount: 1);
    final tr = await openSheet(tester);

    await harness.tap(tester, find.text(tr.onSetDevicesAddDevice));
    await harness.tap(tester, find.text(tr.onSetAddDeviceCamera));
    expect(find.text(tr.onSetAddCameraNew), findsOneWidget);
    expect(find.widgetWithText(TextField, 'B'), findsOneWidget);

    await tapUntil(
      tester,
      find.widgetWithText(FilledButton, tr.onSetAddCameraAction),
      () async => (await readMedia()).devices.length == 2,
    );
    expect(find.text(tr.onSetCameraName('B')), findsOneWidget);

    // The menu is a bordered square, like the one of the take: it shows that it can be pressed.
    final menu = find.ancestor(
      of: find.byIcon(Icons.more_horiz),
      matching: find.byWidgetPredicate((widget) => widget is PopupMenuButton),
    );
    expect(menu, findsWidgets);
    for (final element in menu.evaluate()) {
      final style = (element.widget as PopupMenuButton).style;
      final shape = style?.shape?.resolve({});
      expect(shape, isA<RoundedRectangleBorder>());
      expect((shape! as RoundedRectangleBorder).side.style, BorderStyle.solid);
    }
    await harness.tap(tester, find.byTooltip(tr.onSetDeviceMenuTooltip).first);
    await harness.tap(tester, find.text(tr.onSetDeviceMenuNewReel));
    expect(find.text(tr.onSetNewReelQuestion('A')), findsOneWidget);
    expect(find.text('A002'), findsOneWidget);
    expect(find.text(tr.onSetNewReelFirstClip('C001')), findsOneWidget);

    await tapUntil(tester, find.widgetWithText(FilledButton, tr.onSetNewReelAction), () async {
      final media = await readMedia();

      return media.loads.any((load) => load.label == 'A002');
    });
    expect(find.text(tr.onSetReelName('A002')), findsOneWidget);
  });

  testWidgets("a take with sound shows the recorder, and Without sound takes its line away", (
    tester,
  ) async {
    await openWithTakes(tester, takeCount: 1, hasSound: true);
    final tr = await openSheet(tester);

    expect(find.text(tr.onSetSoundWith), findsOneWidget);
    expect(find.textContaining('0001'), findsWidgets);
    expect(find.text('Son'), findsWidgets);

    await tapUntil(tester, find.text(tr.onSetSoundWithout), () async {
      final media = await readMedia();

      return media.lines.length == 1;
    });

    final media = await readMedia();
    expect(media.lines.single.deviceId, media.devices.first.id);
    expect(find.textContaining('0001'), findsNothing);
  });

  testWidgets("the question of the later numbers has no way out but its two answers", (
    tester,
  ) async {
    await openWithTakes(tester, takeCount: 3);
    final takes = await harness.readTakes();
    final mediaBloc = tester.element(find.byType(OcptOnSetDevicesLine)).read<OcptOnSetMediaBloc>();
    final camera = (await readMedia()).devices.single.id;
    final tr = harness.trOf(tester);
    mediaBloc
      ..add(OcptOnSetMediaSheetOpenedEvent(takeId: takes.first.id))
      ..add(
        OcptOnSetMediaNumberTypedEvent(
          takeId: takes.first.id,
          deviceId: camera,
          fileNumber: 'C011',
        ),
      );
    await harness.pumpUntil(tester, () => find.text('C011 ?').evaluate().isNotEmpty);
    mediaBloc.add(const OcptOnSetMediaSheetCloseRequestedEvent());
    await harness.pumpUntil(
      tester,
      () => find.text(tr.onSetShiftQuestion(2)).evaluate().isNotEmpty,
    );

    // No handle drawn, and the scrim, a drag, the back and Escape leave the question where it is.
    expect(
      find.descendant(of: find.byType(OcptSheetDragZone), matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    await tester.drag(find.byType(OcptSheetDragZone), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text(tr.onSetShiftQuestion(2)), findsOneWidget);
    final scrim = tester.getRect(find.byKey(const ValueKey('on-set-sheet-scrim')));
    await tester.tapAt(scrim.topCenter + const Offset(0, 8));
    await tester.pumpAndSettle();
    await tester.drag(find.text(tr.onSetShiftQuestion(2)), const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text(tr.onSetShiftQuestion(2)), findsOneWidget);
  });

  testWidgets("correcting an earlier take asks once, on closing, whether to shift the others", (
    tester,
  ) async {
    await openWithTakes(tester, takeCount: 3);
    final takes = await harness.readTakes();
    final mediaBloc = tester.element(find.byType(OcptOnSetDevicesLine)).read<OcptOnSetMediaBloc>();
    final camera = (await readMedia()).devices.single.id;
    final tr = harness.trOf(tester);

    mediaBloc
      ..add(OcptOnSetMediaSheetOpenedEvent(takeId: takes.first.id))
      ..add(
        OcptOnSetMediaNumberTypedEvent(
          takeId: takes.first.id,
          deviceId: camera,
          fileNumber: 'C011',
        ),
      );
    await harness.pumpUntil(tester, () => find.text('C011 ?').evaluate().isNotEmpty);

    mediaBloc.add(const OcptOnSetMediaSheetCloseRequestedEvent());
    await harness.pumpUntil(
      tester,
      () => find.text(tr.onSetShiftQuestion(2)).evaluate().isNotEmpty,
    );
    expect(find.widgetWithText(OutlinedButton, tr.onSetShiftOnlyThisAction), findsOneWidget);

    await tapUntil(tester, find.widgetWithText(FilledButton, tr.onSetShiftAction), () async {
      final media = await readMedia();

      return media.lineOf(takes.last.id, camera)!.fileNumber == 'C013';
    });

    // The question is answered: the sheet is gone, the take screen is back.
    expect(find.text(tr.onSetShiftQuestion(2)), findsNothing);
    expect(find.byType(OcptOnSetDevicesLine), findsOneWidget);
  });

  testWidgets("leaving the corrected sheet by another panel still asks whether to shift", (
    tester,
  ) async {
    await openWithTakes(tester, takeCount: 3);
    final takes = await harness.readTakes();
    final mediaBloc = tester.element(find.byType(OcptOnSetDevicesLine)).read<OcptOnSetMediaBloc>();
    final camera = (await readMedia()).devices.single.id;
    final tr = harness.trOf(tester);

    mediaBloc
      ..add(OcptOnSetMediaSheetOpenedEvent(takeId: takes.first.id))
      ..add(
        OcptOnSetMediaNumberTypedEvent(
          takeId: takes.first.id,
          deviceId: camera,
          fileNumber: 'C011',
        ),
      );
    await harness.pumpUntil(tester, () => find.text('C011 ?').evaluate().isNotEmpty);

    // The person goes to the takes from the bottom bar instead of closing the sheet.
    mediaBloc.modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.takes));
    await harness.pumpUntil(
      tester,
      () => find.text(tr.onSetShiftQuestion(2)).evaluate().isNotEmpty,
    );

    await harness.tap(tester, find.widgetWithText(OutlinedButton, tr.onSetShiftOnlyThisAction));

    expect(find.text(tr.onSetShiftQuestion(2)), findsNothing);
    expect((await readMedia()).lineOf(takes.last.id, camera)!.fileNumber, 'C003');
  });
}
