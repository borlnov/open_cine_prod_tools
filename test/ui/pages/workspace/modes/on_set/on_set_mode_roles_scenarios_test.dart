// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_add_device_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cinematographer_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_annotation_painter.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_pager.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Get the words every row going to the shot that follows starts with.
String _nextShotWords(Tr tr) => tr.onSetRoleNextShot('').trim();

/// Find the painters of the marks of a storyboard panel.
final Finder _marks = find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is OcptStoryboardAnnotationOverlayPainter,
);

/// Get the open or closed lock of the support control inside [strip].
Finder _lockOf(Finder strip) => find.descendant(
  of: strip,
  matching: find.byWidgetPredicate(
    (widget) => widget is Icon && (widget.icon == Icons.lock || widget.icon == Icons.lock_open),
  ),
);

/// Scroll the day sheet until [target] is built and visible.
Future<void> _reveal(WidgetTester tester, Finder target) => tester.scrollUntilVisible(
  target,
  200,
  scrollable: find
      .descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
      .first,
);

/// Run the scenarios of the roles of the on-set mode, which drive it from outside through a real
/// project on a phone.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day of [shotCount] shots, the first one being shot with [takeCount] takes, store [role]
  /// as the role of the device and mount the mode.
  ///
  /// The shot carries sound unless [hasSound] says otherwise, and [soundNote] is its sound note.
  Future<List<String>> open(
    WidgetTester tester, {
    required OcptOnSetRole role,
    int shotCount = 2,
    int takeCount = 1,
    int cameras = 1,
    String soundNote = '',
    List<String> tagKeys = const [],
    int panels = 0,
    bool isMarked = false,
    bool hasFloorPlan = false,
    String plannedLens = '',
    bool isWithoutSound = false,
    bool isWithoutCamera = false,
    bool isPreviewed = false,
  }) async {
    await harness.propertiesManager.onSetRole.store(role);
    final shotIds = await harness.seedShots(shotCount);
    await (harness.database.update(harness.database.ocptShotsTable)
          ..where((table) => table.id.equals(shotIds.first)))
        .write(OcptShotsTableCompanion(sound: Value(soundNote), lens: Value(plannedLens)));
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    for (var index = 0; index < takeCount; index++) {
      final takeId = await harness.seedTake(dayId, shotIds.first);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
      for (final key in tagKeys) {
        await harness.projectsManager.onSetTagsService
            .addTag(
              database: harness.database,
              takeId: takeId,
              choice: OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!),
            )
            .okOrFail;
      }
      if (isWithoutSound) {
        await harness.projectsManager.onSetMediaService
            .setTakeHasSound(
              database: harness.database,
              takeId: takeId,
              hasSound: false,
              slateCode: '1A',
            )
            .okOrFail;
      }
      if (isWithoutCamera) {
        final media = await harness.projectsManager.onSetMediaService
            .loadMedia(database: harness.database)
            .valueOrFail;
        for (final camera in media.camerasOf(takeId)) {
          await harness.projectsManager.onSetMediaService
              .removeFromTake(database: harness.database, takeId: takeId, deviceId: camera.id)
              .okOrFail;
        }
      }
      for (var camera = 1; camera < cameras; camera++) {
        await harness.projectsManager.onSetMediaService
            .createCamera(database: harness.database, takeId: takeId, label: 'Cam $camera')
            .okOrFail;
      }
    }
    for (var index = 0; index < panels; index++) {
      await harness.seedPanel(shotIds.first, isMarked: isMarked);
    }
    if (hasFloorPlan) {
      await harness.seedFloorPlan(shotIds.first);
    }
    if (isPreviewed) {
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      await tester.runAsync(() => harness.projectsManager.previewVersion(version!.id));
    }
    await harness.mount(tester);

    return shotIds;
  }

  /// Read the devices and the opinions back from the database.
  Future<List<OcptTakeMediaRow>> readLines() async {
    final rows = await harness.database.select(harness.database.ocptTakeMediaTable).get();

    return [
      for (final row in rows)
        if (!row.isDeleted) row,
    ];
  }

  /// Read the live tags back from the database.
  Future<List<OcptTakeTagRow>> readTags() async {
    final rows = await harness.database.select(harness.database.ocptTakeTagsTable).get();

    return [
      for (final row in rows)
        if (!row.isDeleted) row,
    ];
  }

  group('the storyboard marks', () {
    for (final role in [
      OcptOnSetRole.cinematographer,
      OcptOnSetRole.director,
      OcptOnSetRole.setAndProps,
    ]) {
      testWidgets('are drawn on the strip and in full screen for the ${role.name}', (tester) async {
        await open(tester, role: role, panels: 1, isMarked: true);

        expect(_marks, findsOneWidget);

        await tester.ensureVisible(find.byType(OcptOnSetStoryboardStrip));
        await harness.tap(tester, find.byType(OcptReferencedImage));
        expect(
          find.descendant(of: find.byType(OcptStoryboardPager), matching: _marks),
          findsOneWidget,
        );
      });
    }
  });

  group('the storyboard pictures', () {
    /// Seed a day of two shots, the first one being shot, then give the shot [index] one panel per
    /// entry of [withImage], holding an image where it is true.
    Future<List<String>> openPanels(
      WidgetTester tester,
      List<bool> withImage, {
      int index = 0,
      bool hasFloorPlan = false,
    }) async {
      await harness.propertiesManager.onSetRole.store(OcptOnSetRole.cinematographer);
      final shotIds = await harness.seedShots(2);
      final dayId = await harness.seedDayWithShots(_day, shotIds);
      await harness.designate(dayId, shotIds.first);
      await harness.seedTake(dayId, shotIds.first);
      final panelIds = [
        for (final hasImage in withImage)
          await harness.seedPanel(shotIds[index], hasImage: hasImage),
      ];
      if (hasFloorPlan) {
        await harness.seedFloorPlan(shotIds.first);
      }
      await harness.mount(tester);

      return panelIds;
    }

    /// Get the pictures of the strip.
    final pictures = find.descendant(
      of: find.byType(OcptOnSetStoryboardStrip),
      matching: find.byType(OcptReferencedImage),
    );

    testWidgets('show that the file is missing on the strip', (tester) async {
      await openPanels(tester, [true]);

      expect(
        find.descendant(
          of: find.byType(OcptOnSetStoryboardStrip),
          matching: find.byIcon(Icons.image_not_supported_outlined),
        ),
        findsOneWidget,
      );
    });

    testWidgets('name the shot and the rank of the panel among all of them, full screen', (
      tester,
    ) async {
      await openPanels(tester, [false, true, true]);
      final tr = harness.trOf(tester);
      final code = (await harness.readShots()).first.code;

      expect(pictures, findsNWidgets(2));
      for (final (index, rank) in [(0, 2), (1, 3)]) {
        await harness.tap(tester, pictures.at(index));
        expect(find.text('Storyboard · $code · $rank/3'), findsOneWidget);
        await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      }
    });

    testWidgets('leave no strip when no panel holds an image', (tester) async {
      await openPanels(tester, [false]);

      expect(find.byType(OcptOnSetStoryboardStrip), findsNothing);
    });

    testWidgets('are shown on the sheet of a shot from its first panel holding one', (
      tester,
    ) async {
      final panelIds = await openPanels(tester, [false, true], index: 1);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.textContaining(_nextShotWords(tr)));

      expect(
        tester
            .widget<OcptStoryboardPicture>(
              find.descendant(
                of: find.byType(OcptOnSetShotSheet),
                matching: find.byType(OcptStoryboardPicture),
              ),
            )
            .panel
            .id,
        panelIds.last,
      );
    });

    testWidgets('say there is no panel once the last one is deleted elsewhere', (tester) async {
      final panelIds = await openPanels(tester, [true]);
      final tr = harness.trOf(tester);
      await harness.tap(tester, pictures);
      final modeBloc = tester.element(find.byType(OcptOnSetStoryboardPanel)).read<OcptOnSetBloc>();

      await tester.runAsync(
        () => harness.projectsManager.storyboardService
            .deletePanel(database: harness.database, panelId: panelIds.single)
            .okOrFail,
      );
      var isReloaded = false;
      unawaited(
        modeBloc.reload(OcptOnSetReloadScope.values.toSet()).then((_) => isReloaded = true),
      );
      await harness.pumpUntil(tester, () => isReloaded);

      expect(find.text(tr.shotListBoardNoPanelYetHint), findsOneWidget);
      expect(find.textContaining('0/0'), findsNothing);
      expect(find.text(tr.onSetShotSheetStoryboard), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.byType(OcptOnSetStoryboardPanel), findsNothing);
    });

    testWidgets('keep the title on the image shown when panels come back', (tester) async {
      await harness.propertiesManager.onSetRole.store(OcptOnSetRole.cinematographer);
      final shotIds = await harness.seedShots(3);
      final dayId = await harness.seedDayWithShots(_day, shotIds);
      await harness.designate(dayId, shotIds.first);
      for (final shotId in [shotIds.first, shotIds.last]) {
        for (var rank = 1; rank <= 3; rank++) {
          final panelId = await harness.seedPanel(shotId);
          await harness.projectsManager.storyboardService
              .updatePanelComment(
                database: harness.database,
                panelId: panelId,
                comment: 'panel $rank of ${shotIds.indexOf(shotId) + 1}',
              )
              .okOrFail;
        }
      }
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      final code = (await harness.readShots()).last.code;
      await harness.tap(tester, pictures.first);
      await harness.tap(tester, find.byTooltip(tr.storyboardPagerNext));
      final modeBloc = tester.element(find.byType(OcptOnSetStoryboardPanel)).read<OcptOnSetBloc>();

      // The shot being shot moves on another device: first to one with no panel.
      for (final shotId in [shotIds[1], shotIds.last]) {
        await tester.runAsync(() => harness.designate(dayId, shotId));
        var isReloaded = false;
        unawaited(
          modeBloc.reload(OcptOnSetReloadScope.values.toSet()).then((_) => isReloaded = true),
        );
        await harness.pumpUntil(tester, () => isReloaded);
      }

      expect(find.text(tr.onSetStoryboardTitle(code, 2, 3)), findsOneWidget);
      expect(find.text('panel 2 of 3'), findsOneWidget);
    });

    testWidgets('and the floor plan are buttons with a name for a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await openPanels(tester, [false, true], hasFloorPlan: true);
      final tr = harness.trOf(tester);

      for (final label in ['${tr.onSetShotSheetStoryboard} 2/2', tr.conflictKindFloorPlan]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          matchesSemantics(
            label: label,
            isButton: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );
      }
      semantics.dispose();
    });
  });

  group('the role', () {
    testWidgets('is chosen in the day sheet among the seven roles, and loses nothing', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.scriptSupervisor);
      final tr = harness.trOf(tester);
      final takesBefore = await harness.readTakes();

      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
      expect(find.text(tr.onSetSheetRoleTitle), findsOneWidget);
      for (final label in [
        tr.onSetRoleScriptSupervisor,
        tr.onSetRoleCinematographer,
        tr.onSetRoleDirector,
        tr.onSetRoleSound,
        tr.onSetRoleProduction,
        tr.onSetRoleHairMakeUpCostume,
        tr.onSetRoleSetAndProps,
      ]) {
        await _reveal(tester, find.text(label));
        expect(find.text(label), findsOneWidget);
      }
      expect(OcptOnSetRole.values, hasLength(7));

      await harness.tap(tester, find.text(tr.onSetRoleCinematographer));
      expect(await harness.propertiesManager.onSetRole.loadOrNull(), OcptOnSetRole.cinematographer);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      expect(find.text(tr.onSetContinuityPhoto), findsWidgets);
      expect(find.textContaining(tr.onSetRoleChipCinematographer), findsOneWidget);
      expect(await harness.readTakes(), takesBefore);

      // Back to the first role: the take is still there to judge.
      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
      await harness.tap(tester, find.text(tr.onSetRoleScriptSupervisor));
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.text(tr.onSetValidateShot), findsOneWidget);
      expect(
        await harness.propertiesManager.onSetRole.loadOrNull(),
        OcptOnSetRole.scriptSupervisor,
      );
    });

    testWidgets('is read back from this device when the mode opens', (tester) async {
      await open(tester, role: OcptOnSetRole.sound);
      final tr = harness.trOf(tester);

      expect(find.textContaining(' · ${tr.onSetRoleChipSound}'), findsOneWidget);
      expect(find.text(tr.onSetRoleSoundOnlyOfDay(0)), findsOneWidget);
    });
  });

  group('the director of photography', () {
    testWidgets('judges each camera and notes on it without being asked which', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer, cameras: 2);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetTakeTitle(1)), findsOneWidget);
      expect(find.text(tr.onSetVerdictGood), findsNWidgets(2));
      expect(find.byType(OcptOnSetDeviceStrip), findsNWidgets(2));
      expect(find.text(tr.onSetCircled), findsNothing);

      // The opinion of the first camera goes through the devices' own write.
      await tester.tap(find.text(tr.onSetVerdictNoGood).first);
      await harness.pumpUntil(tester, () => true);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      final lines = await tester.runAsync(readLines);
      expect(lines!.where((line) => line.verdict == OcptTakeVerdict.noGood), hasLength(1));

      // The note button of the second camera opens the picture notes on it: no question follows.
      await harness.tap(tester, find.byTooltip(tr.onSetRoleCameraNote('Cam 1')));
      expect(find.byType(OcptOnSetNotesSheet), findsOneWidget);
      await tester.tap(find.text(tr.onSetTagPhraseBlur));
      await harness.pumpUntil(tester, () => find.text(tr.onSetNotesWhichCamera).evaluate().isEmpty);
      expect(find.text(tr.onSetNotesWhichCamera), findsNothing);
      final tag = (await readTags()).single;
      expect(tag.phraseKey, 'blur');
      expect((await readLines()).where((line) => line.deviceId == tag.deviceId), isNotEmpty);
      expect(tag.deviceId, isNotNull);
      final camerasOfTake =
          (await harness.projectsManager.onSetMediaService
                  .loadMedia(database: harness.database)
                  .valueOrFail)
              .devices;
      expect(camerasOfTake.firstWhere((device) => device.id == tag.deviceId).label, 'Cam 1');

      // Back on the body, the note is told on the picture row, with its cross.
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.byType(InputChip), findsOneWidget);
    });

    testWidgets('opens the shot that follows and the numbers of the take, on its own cameras', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.cinematographer);
      final tr = harness.trOf(tester);

      // The line of what is mounted replaces the row that was named "Numbers".
      await harness.tap(tester, _lockOf(find.byType(OcptOnSetDeviceStrip)));
      expect(find.text(tr.onSetDevicesTitle(1)), findsOneWidget);
      // The sheet holds the cameras only: the sound control is the sound mixer's.
      expect(find.text(tr.onSetSoundWith), findsNothing);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      await harness.tap(tester, find.textContaining(_nextShotWords(tr)));
      expect(find.text(tr.onSetShotSheetNote), findsWidgets);
    });

    testWidgets('reads the lens under the camera and changes it with one touch', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer);
      final tr = harness.trOf(tester);
      final takeId = (await harness.readTakes()).single.id;
      final media = await harness.projectsManager.onSetMediaService
          .loadMedia(database: harness.database)
          .valueOrFail;
      final cameraId = media.devices
          .firstWhere((device) => device.kind == OcptRecordingDeviceKind.camera)
          .id;

      // No lens is mounted yet: the control is open to say one.
      expect(find.text(tr.onSetStripLensEmpty), findsOneWidget);
      await harness.tap(tester, find.text(tr.onSetStripLensEmpty));
      expect(find.text(tr.onSetLensDialogTitle), findsOneWidget);
      await tester.enterText(find.byType(TextField), '35 mm');
      await tester.tap(find.text(tr.onSetSaveAction));
      await harness.pumpUntil(tester, () => find.text('35 mm').evaluate().isNotEmpty);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

      expect(find.text('35 mm'), findsOneWidget);
      final line = (await tester.runAsync(readLines))!
          .singleWhere((line) => line.deviceId == cameraId);
      expect(line.lens, '35 mm');
      expect(line.takeId, takeId);

      // The next take of the camera is born with the lens, which is read where it is shot.
      final first = (await harness.readTakes()).single;
      await harness.seedTake(first.shootingDayId, first.shotId!);
      expect(
        (await readLines()).where((line) => line.deviceId == cameraId).map((line) => line.lens),
        ['35 mm', '35 mm'],
      );
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => find.text(tr.onSetTakeTitle(2)).evaluate().isNotEmpty);
      expect(find.text('35 mm'), findsOneWidget);
    });

    testWidgets('proposes the lenses already typed, and a touch on one writes it', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer, plannedLens: '50 mm');
      final tr = harness.trOf(tester);
      final cameraId =
          (await harness.projectsManager.onSetMediaService
                  .loadMedia(database: harness.database)
                  .valueOrFail)
              .devices
              .firstWhere((device) => device.kind == OcptRecordingDeviceKind.camera)
              .id;

      await harness.tap(tester, find.text(tr.onSetStripLensPlanned('50 mm')));
      await tester.enterText(find.byType(TextField), '35 mm');
      await tester.tap(find.text(tr.onSetSaveAction));
      await harness.pumpUntil(tester, () => find.textContaining('35 mm').evaluate().isNotEmpty);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      final modeState = tester
          .element(find.byType(OcptOnSetCinematographerBody))
          .read<OcptOnSetBloc>()
          .state;
      expect(modeState.knownLenses, ['35 mm', '50 mm']);

      // The chips are the lenses of the project: the one mounted, then the one only planned.
      await harness.tap(tester, find.textContaining('35 mm'));
      final chips = find.descendant(
        of: find.byType(OcptPopupDialog),
        matching: find.byType(OcptOnSetControl),
      );
      expect(chips, findsNWidgets(2));
      expect(find.descendant(of: chips.last, matching: find.text('50 mm')), findsOneWidget);
      await harness.tap(tester, chips.last);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

      expect(find.byType(OcptPopupDialog), findsNothing);
      final line = (await tester.runAsync(readLines))!
          .singleWhere((line) => line.deviceId == cameraId);
      expect(line.lens, '50 mm');
    });

    testWidgets('says without sound in the title of a take set without sound', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer, isWithoutSound: true);
      final tr = harness.trOf(tester);
      final suffix = tr.onSetRoleTakeWithoutSound('').trim();

      expect(find.textContaining(suffix), findsOneWidget);
    });

    testWidgets('has a dashed row to add a camera when the take has none, opening the cameras', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.cinematographer, isWithoutCamera: true);
      final tr = harness.trOf(tester);

      expect(find.byType(OcptOnSetDeviceStrip), findsNothing);
      await harness.tap(tester, find.text(tr.onSetRoleNoCameraAdd));
      expect(find.text(tr.onSetDevicesAddCamera), findsOneWidget);
      expect(find.text(tr.onSetDevicesAddDevice), findsNothing);
      await harness.tap(tester, find.text(tr.onSetDevicesAddCamera));

      // It goes straight to the cameras, without asking whether it is a camera or a recorder.
      expect(find.text(tr.onSetAddCameraTitle), findsOneWidget);
      expect(find.text(tr.onSetAddDeviceRecorder), findsNothing);
    });

    testWidgets('has no dashed row to add a camera under a preview, which only looks', (
      tester,
    ) async {
      await open(
        tester,
        role: OcptOnSetRole.cinematographer,
        isWithoutCamera: true,
        isPreviewed: true,
      );
      final tr = harness.trOf(tester);

      // A preview has no current shot: it looks at one through the list of the shots.
      await harness.tap(tester, find.text(tr.onSetPickAnotherShot));
      await harness.tap(tester, find.text('08:00'));

      expect(find.text(tr.onSetNoCurrentShot), findsNothing);
      expect(find.text(tr.onSetRoleNoCameraAdd), findsNothing);
      expect(find.byType(OcptOnSetDeviceStrip), findsNothing);
    });

    testWidgets('has no row to add a camera when the take has one', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetRoleNoCameraAdd), findsNothing);
    });

    testWidgets(
      'proposes the lens the shot list plans and writes nothing before the dialog is saved',
      (tester) async {
        await open(tester, role: OcptOnSetRole.cinematographer, plannedLens: '50 mm');
        final tr = harness.trOf(tester);

        expect(find.text(tr.onSetStripLensPlanned('50 mm')), findsOneWidget);
        expect((await readLines()).map((line) => line.lens), everyElement(isEmpty));
        await harness.tap(tester, find.text(tr.onSetStripLensPlanned('50 mm')));

        // The dialog opens on the planned lens, and cancelling leaves the take as it was.
        expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, '50 mm');
        await tester.tap(find.text(tr.onSetCancelAction));
        await tester.pumpAndSettle();
        expect((await readLines()).map((line) => line.lens), everyElement(isEmpty));
      },
    );

    testWidgets('shows the storyboard panels of the shot, and each opens full screen', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.cinematographer, panels: 2);
      final tr = harness.trOf(tester);

      expect(find.byType(OcptOnSetStoryboardStrip), findsOneWidget);
      expect(find.byType(OcptReferencedImage), findsNWidgets(2));
      expect(tester.getSize(find.byType(OcptOnSetStoryboardStrip)).height, 96);

      await harness.tap(tester, find.byType(OcptReferencedImage).last);
      expect(find.text(tr.onSetStoryboardTitle('1/1', 2, 2)), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.text(tr.onSetStoryboardTitle('1/1', 2, 2)), findsNothing);
      expect(find.byType(OcptOnSetStoryboardStrip), findsOneWidget);
    });

    testWidgets('draws the marks on the strip, in full screen and on the shot sheet', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.cinematographer, panels: 1, isMarked: true);
      final tr = harness.trOf(tester);

      expect(_marks, findsOneWidget);

      // The banner's left part opens the sheet; its middle is under the status pill on a phone.
      await tester.tapAt(
        tester.getTopLeft(find.byType(OcptOnSetShotBanner)) + const Offset(40, 24),
      );
      await harness.pumpUntil(tester, () => find.byType(OcptOnSetShotSheet).evaluate().isNotEmpty);
      await tester.scrollUntilVisible(
        find.text(tr.onSetShotSheetStoryboard),
        200,
        scrollable: find
            .descendant(of: find.byType(OcptOnSetShotSheet), matching: find.byType(Scrollable))
            .first,
      );
      expect(
        find.descendant(of: find.byType(OcptOnSetShotSheet), matching: _marks),
        findsOneWidget,
      );
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      await harness.tap(tester, find.byType(OcptReferencedImage));
      expect(
        find.descendant(of: find.byType(OcptStoryboardPager), matching: _marks),
        findsOneWidget,
      );
    });

    testWidgets('has no strip when the shot has no storyboard panel', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer);

      expect(find.byType(OcptReferencedImage), findsNothing);
    });

    testWidgets('sees the first take of the shot ready before any gesture made on it', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.cinematographer, takeCount: 0);
      final tr = harness.trOf(tester);
      await harness.pumpUntil(tester, () => find.text(tr.onSetTakeTitle(1)).evaluate().isNotEmpty);

      expect(find.text(tr.onSetNoTake), findsNothing);
      expect(find.text(tr.onSetTakeTitle(1)), findsOneWidget);
      expect(find.byType(OcptOnSetDeviceStrip), findsOneWidget);
      expect(await harness.readTakes(), isEmpty);
      expect(find.textContaining(_nextShotWords(tr)), findsOneWidget);
      // The one gesture of the role is the photo.
      expect(find.text(tr.onSetContinuityPhoto), findsOneWidget);
    });

    testWidgets('follows the latest take, and a past one when it is looked at', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer, takeCount: 2);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetTakeTitle(2)), findsOneWidget);
      await harness.tap(tester, find.text(tr.onSetTakesAccess));
      await harness.tap(tester, find.text('1').first);
      expect(find.text(tr.onSetTakeTitle(1)), findsOneWidget);
      await harness.tap(tester, find.text(tr.onSetTakeNextLabel(2)));
      expect(find.text(tr.onSetTakeTitle(2)), findsOneWidget);
    });
  });

  group('the director', () {
    testWidgets('sees the strip and the floor plan under the buttons, each opening in full', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.director, panels: 1, hasFloorPlan: true);
      final tr = harness.trOf(tester);

      final newShot = tester.getBottomLeft(find.text(tr.onSetNewShotOpen)).dy;
      final strip = find.byType(OcptOnSetStoryboardStrip);
      final plan = find.byType(OcptOnSetFloorPlan);
      expect(tester.getTopLeft(strip).dy, greaterThan(newShot));
      expect(tester.getTopLeft(plan).dy, greaterThan(tester.getBottomLeft(strip).dy));

      await tester.ensureVisible(strip);
      await harness.tap(tester, find.byType(OcptReferencedImage));
      expect(find.text(tr.onSetStoryboardTitle('1/1', 1, 1)), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.byType(OcptStoryboardPager), findsNothing);

      await tester.ensureVisible(plan);
      await harness.tap(tester, plan);
      expect(find.byType(OcptOnSetFloorPlanPanel), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.byType(OcptOnSetFloorPlanPanel), findsNothing);
    });

    testWidgets('has neither strip nor floor plan when the shot has none', (tester) async {
      await open(tester, role: OcptOnSetRole.director);

      expect(find.byType(OcptOnSetStoryboardStrip), findsNothing);
      expect(find.byType(OcptOnSetFloorPlan), findsNothing);
    });

    testWidgets('reads the take, circles it, validates the shot and asks for a new one', (
      tester,
    ) async {
      final shotIds = await open(tester, role: OcptOnSetRole.director);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetTakeTitle(1)), findsOneWidget);
      expect(find.text(tr.onSetRoleNoNote), findsOneWidget);
      expect(find.text(tr.onSetVerdictGood), findsNothing);
      expect(find.text(tr.onSetAddTake(2)), findsOneWidget);

      await tester.tap(find.text(tr.onSetCircled));
      await harness.pumpUntil(tester, () => true);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      expect((await tester.runAsync(harness.readTakes))!.single.isCircled, isTrue);

      await harness.tap(tester, find.text(tr.onSetValidateShot));
      await harness.pumpUntil(
        tester,
        () => find.text(tr.onSetStatusValidated).evaluate().isNotEmpty,
      );
      expect((await harness.readShot(shotIds.first)).status, OcptShotStatus.shot);

      await harness.tap(tester, find.text(tr.onSetNewShotOpen));
      expect(find.byType(OcptOnSetNewShotSheet), findsOneWidget);
    });

    testWidgets(
      'takes a note off with its cross, and adds the next take like the script supervisor',
      (tester) async {
        await open(tester, role: OcptOnSetRole.director, tagKeys: ['falseStart']);
        final tr = harness.trOf(tester);

        expect(find.text(tr.onSetTagPhraseFalseStart), findsOneWidget);
        expect(find.text(tr.onSetRoleNoNote), findsNothing);
        await tester.tap(find.byIcon(Icons.clear));
        await harness.pumpUntil(tester, () => find.text(tr.onSetRoleNoNote).evaluate().isNotEmpty);
        expect(await readTags(), isEmpty);

        await tester.tap(find.text(tr.onSetAddTake(2)));
        await harness.pumpUntil(
          tester,
          () => find.text(tr.onSetTakeTitle(2)).evaluate().isNotEmpty,
        );
        expect((await harness.readTakes()), hasLength(2));
      },
    );

    testWidgets('sees the first take of the shot ready, with the decisions', (tester) async {
      await open(tester, role: OcptOnSetRole.director, takeCount: 0);
      final tr = harness.trOf(tester);
      await harness.pumpUntil(tester, () => find.text(tr.onSetTakeTitle(1)).evaluate().isNotEmpty);

      expect(find.text(tr.onSetNoTake), findsNothing);
      expect(find.text(tr.onSetValidateShot), findsOneWidget);
      expect(find.text(tr.onSetNewShotOpen), findsOneWidget);
      // The bar starts the first take, the one the director's body shows ready.
      expect(find.text(tr.onSetTimerStart), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(OcptOnSetBottomBar),
          matching: find.text(tr.onSetAddTake(1)),
        ),
        findsNothing,
      );
      expect(find.text(tr.onSetCircled), findsOneWidget);
      expect(await harness.readTakes(), isEmpty);
    });
  });

  group('the sound mixer', () {
    testWidgets('judges each recorder, notes on the sound and reads the shot note', (tester) async {
      await open(tester, role: OcptOnSetRole.sound, soundNote: 'Wind from the east');
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetTakeTitle(1)), findsOneWidget);
      expect(find.text(tr.onSetSoundWith), findsOneWidget);
      expect(find.text('Wind from the east'), findsOneWidget);
      expect(find.byType(OcptOnSetDeviceStrip), findsOneWidget);
      // No camera line shows to the sound mixer.
      expect(find.byIcon(Icons.camera_outlined), findsNothing);

      await tester.tap(find.text(tr.onSetVerdictGood));
      await harness.pumpUntil(tester, () => true);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      final lines = await tester.runAsync(readLines);
      expect(lines!.where((line) => line.verdict == OcptTakeVerdict.good), hasLength(1));

      await harness.tap(tester, find.text(tr.onSetNotesAdd));
      expect(find.byType(OcptOnSetNotesSheet), findsOneWidget);
      expect(find.text(tr.onSetTagPhraseMicRustle), findsOneWidget);
    });

    testWidgets('has no recorder row on a take without sound', (tester) async {
      await open(tester, role: OcptOnSetRole.sound);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.onSetSoundWithout));
      await harness.pumpUntil(tester, () => find.text(tr.onSetVerdictGood).evaluate().isEmpty);

      expect(find.text(tr.onSetVerdictGood), findsNothing);
      expect(find.text(tr.onSetNotesAdd), findsOneWidget);
    });

    testWidgets('opens the sound-only takes of the day, the numbers and the sound only kinds', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.sound);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.onSetRoleSoundOnlyOfDay(0)));
      expect(find.text(tr.onSetSoundOnlyEmpty), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      await harness.tap(tester, _lockOf(find.byType(OcptOnSetDeviceStrip)));
      expect(find.text(tr.onSetDevicesTitle(1)), findsOneWidget);
      // The sheet opens on the recorders and the sound control, not on the cameras.
      expect(
        find.descendant(
          of: find.byType(OcptOnSetDevicesSheet),
          matching: find.text(tr.onSetSoundWith),
        ),
        findsOneWidget,
      );
      expect(find.text(tr.onSetCameraName('A')), findsNothing);
      expect(find.text(tr.onSetDevicesOtherPicture(1)), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      await harness.tap(tester, find.text(tr.onSetSoundOnlyGesture));
      expect(find.text(tr.onSetSoundOnlyKindsHintLines), findsOneWidget);
    });

    testWidgets('adds a recorder from the sound sheet, without asking which kind of device', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.sound);
      final tr = harness.trOf(tester);

      await harness.tap(tester, _lockOf(find.byType(OcptOnSetDeviceStrip)));
      await harness.tap(tester, find.text(tr.onSetAddRecorderTitle));

      expect(find.byType(OcptOnSetAddDeviceSheet), findsNothing);
      expect(find.text(tr.onSetAddDeviceCamera), findsNothing);
      expect(find.text(tr.onSetAddRecorderTitle), findsWidgets);
    });

    testWidgets('sees the first take of the shot ready, with its sound control', (tester) async {
      await open(tester, role: OcptOnSetRole.sound, takeCount: 0, soundNote: 'Rain');
      final tr = harness.trOf(tester);
      await harness.pumpUntil(tester, () => find.text(tr.onSetTakeTitle(1)).evaluate().isNotEmpty);

      expect(find.text(tr.onSetNoTake), findsNothing);
      expect(find.text(tr.onSetSoundWith), findsOneWidget);
      expect(find.text('Rain'), findsOneWidget);
      expect(find.text(tr.onSetRoleSoundOnlyOfDay(0)), findsOneWidget);
      expect(find.byType(OcptOnSetDeviceStrip), findsOneWidget);
      expect(await harness.readTakes(), isEmpty);
    });
  });
}
