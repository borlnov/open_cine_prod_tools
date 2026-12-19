// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Get the words every row going to the shot that follows starts with.
String _nextShotWords(Tr tr) => tr.onSetRoleNextShot('').trim();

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
  }) async {
    await harness.propertiesManager.onSetRole.store(role);
    final shotIds = await harness.seedShots(shotCount);
    await (harness.database.update(harness.database.ocptShotsTable)
          ..where((table) => table.id.equals(shotIds.first)))
        .write(OcptShotsTableCompanion(sound: Value(soundNote)));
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
      for (var camera = 1; camera < cameras; camera++) {
        await harness.projectsManager.onSetMediaService
            .createCamera(database: harness.database, takeId: takeId, label: 'Cam $camera')
            .okOrFail;
      }
    }
    for (var index = 0; index < panels; index++) {
      final panelId = await harness.projectsManager.storyboardService
          .addPanel(database: harness.database, shotId: shotIds.first)
          .valueOrFail;
      await harness.projectsManager.storyboardService
          .replacePanelImage(
            database: harness.database,
            panelId: panelId,
            path: '/missing/panel-$index.png',
          )
          .okOrFail;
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
      expect(await harness.propertiesManager.onSetRole.load(), OcptOnSetRole.cinematographer);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      expect(find.text(tr.onSetContinuityPhoto), findsWidgets);
      expect(find.textContaining(tr.onSetRoleChipCinematographer), findsOneWidget);
      expect(await harness.readTakes(), takesBefore);

      // Back to the first role: the take is still there to judge.
      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
      await harness.tap(tester, find.text(tr.onSetRoleScriptSupervisor));
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.text(tr.onSetValidateShot), findsOneWidget);
      expect(await harness.propertiesManager.onSetRole.load(), OcptOnSetRole.scriptSupervisor);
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
      expect(find.text(tr.onSetRoleNumbers), findsOneWidget);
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

    testWidgets('opens the shot that follows and the numbers of the take', (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.onSetRoleNumbers));
      expect(find.text(tr.onSetDevicesTitle(1)), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      await harness.tap(tester, find.textContaining(_nextShotWords(tr)));
      expect(find.text(tr.onSetShotSheetNote), findsWidgets);
    });

    testWidgets('shows the storyboard panels of the shot, and each opens full screen', (
      tester,
    ) async {
      await open(tester, role: OcptOnSetRole.cinematographer, panels: 2);
      final tr = harness.trOf(tester);

      expect(find.byType(OcptOnSetStoryboardStrip), findsOneWidget);
      expect(find.byType(OcptReferencedImage), findsNWidgets(2));
      expect(tester.getSize(find.byType(OcptOnSetStoryboardStrip)).height, 96);

      await harness.tap(tester, find.byType(OcptReferencedImage).last);
      expect(find.text(tr.onSetStoryboardTitle(2, 2)), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.text(tr.onSetStoryboardTitle(2, 2)), findsNothing);
      expect(find.byType(OcptOnSetStoryboardStrip), findsOneWidget);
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
      expect(find.text(tr.onSetRoleNumbers), findsOneWidget);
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
      expect(find.text(tr.onSetRoleNumbersAndMics), findsOneWidget);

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

      await harness.tap(tester, find.text(tr.onSetRoleNumbersAndMics));
      expect(find.text(tr.onSetDevicesTitle(1)), findsOneWidget);
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      await harness.tap(tester, find.text(tr.onSetSoundOnlyGesture));
      expect(find.text(tr.onSetSoundOnlyKindsHintLines), findsOneWidget);
    });

    testWidgets('sees the first take of the shot ready, with its sound control', (tester) async {
      await open(tester, role: OcptOnSetRole.sound, takeCount: 0, soundNote: 'Rain');
      final tr = harness.trOf(tester);
      await harness.pumpUntil(tester, () => find.text(tr.onSetTakeTitle(1)).evaluate().isNotEmpty);

      expect(find.text(tr.onSetNoTake), findsNothing);
      expect(find.text(tr.onSetSoundWith), findsOneWidget);
      expect(find.text('Rain'), findsOneWidget);
      expect(find.text(tr.onSetRoleSoundOnlyOfDay(0)), findsOneWidget);
      expect(find.text(tr.onSetRoleNumbersAndMics), findsOneWidget);
      expect(await harness.readTakes(), isEmpty);
    });
  });
}
