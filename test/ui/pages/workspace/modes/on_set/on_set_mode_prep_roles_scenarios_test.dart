// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_prep_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_tile.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_viewer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_prep_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_view.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../../../../on_set_photo_test_doubles.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// The ids a seeded day is made of.
typedef _Seed = ({
  String dayId,
  List<String> shotIds,
  String firstSceneId,
  String secondSceneId,
  String roleId,
});

/// Find the segment of a preparation body worded [label], which the bottom bar's own access may
/// share.
Finder _segment(String label) =>
    find.descendant(of: find.byType(OcptOnSetPrepSegments), matching: find.text(label));

/// Scroll the day sheet until [target] is built and visible.
Future<void> _reveal(WidgetTester tester, Finder target) => tester.scrollUntilVisible(
  target,
  200,
  scrollable: find
      .descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
      .first,
);

/// Run the scenarios of the roles that prepare what follows (production, costume hair and make-up,
/// set and props), which drive the on-set mode from outside through a real project on a phone.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Create an element of [category] named [name] and need it in [sceneId], with the [quantity]
  /// and [notes] of that sequence, worn by [roleId] when given. Answers the element's id.
  Future<String> need(
    String name,
    OcptElementCategory category,
    String sceneId, {
    String quantity = '',
    String notes = '',
    String? roleId,
  }) async {
    final service = harness.projectsManager.elementsService;
    final id = await service
        .createElement(
          database: harness.database,
          name: name,
          category: category,
          sourceKind: OcptElementSourceKind.owned,
        )
        .valueOrFail;
    await service
        .addSceneElement(
          database: harness.database,
          sceneId: sceneId,
          elementId: id,
          quantity: quantity,
          notes: notes,
        )
        .valueOrFail;
    if (roleId != null) {
      await service
          .addRoleElement(database: harness.database, roleId: roleId, elementId: id)
          .valueOrFail;
    }

    return id;
  }

  /// Seed two shots in the first sequence and one in the second (which names the role Léa), a day
  /// holding them in this order with a meal, a move and a wrap in between, and store [role].
  ///
  /// The shot of index [liveIndex] is the one being shot, or none when it is null.
  Future<_Seed> seed(OcptOnSetRole role, {int? liveIndex = 0}) async {
    await harness.propertiesManager.onSetRole.store(role);
    final firstIds = await harness.seedShots(2);
    final snapshot = await harness.projectsManager.shotListService
        .loadShotList(
          database: harness.database,
          screenplayId: harness.screenplayId,
          episodeNumber: null,
        )
        .valueOrFail;
    final scenes = snapshot.sequences.whereType<OcptSceneShotSequence>().toList();
    final secondSceneId = scenes[1].sceneId;
    final secondShot = await harness.projectsManager.shotListService
        .createShot(
          database: harness.database,
          screenplayId: harness.screenplayId,
          sceneId: secondSceneId,
        )
        .maybeValueOrFail;
    final roleId = await harness.projectsManager.roleIndexService
        .addRole(
          database: harness.database,
          screenplayId: harness.screenplayId,
          name: 'Léa',
          kind: OcptRoleKind.speaking,
        )
        .valueOrFail;
    await harness.projectsManager.shotListService
        .attachCharacter(database: harness.database, shotId: secondShot!, roleId: roleId)
        .okOrFail;

    final shotIds = [...firstIds, secondShot];
    final dayId = await harness.seedDayWithShots(_day, shotIds.sublist(0, 2));
    final schedule = harness.projectsManager.scheduleService;
    final slotId = (await schedule.loadSchedule(database: harness.database).valueOrFail)
        .slotsByDayId[dayId]!
        .first
        .id;
    await schedule
        .createBlock(database: harness.database, slotId: slotId, kind: OcptShootingBlockKind.meal)
        .maybeValueOrFail;
    await schedule
        .placeShot(database: harness.database, slotId: slotId, shotId: secondShot)
        .maybeValueOrFail;
    await schedule
        .createBlock(database: harness.database, slotId: slotId, kind: OcptShootingBlockKind.wrap)
        .maybeValueOrFail;
    if (liveIndex != null) {
      await harness.designate(dayId, shotIds[liveIndex]);
    }

    return (
      dayId: dayId,
      shotIds: shotIds,
      firstSceneId: scenes.first.sceneId,
      secondSceneId: secondSceneId,
      roleId: roleId,
    );
  }

  group('the role list', () {
    testWidgets('holds seven roles, which the day sheet offers and the device keeps', (
      tester,
    ) async {
      await seed(OcptOnSetRole.scriptSupervisor);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(OcptOnSetRole.values, hasLength(7));
      await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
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

      for (final role in [
        OcptOnSetRole.production,
        OcptOnSetRole.hairMakeUpCostume,
        OcptOnSetRole.setAndProps,
      ]) {
        final label = switch (role) {
          OcptOnSetRole.production => tr.onSetRoleProduction,
          OcptOnSetRole.hairMakeUpCostume => tr.onSetRoleHairMakeUpCostume,
          _ => tr.onSetRoleSetAndProps,
        };
        await _reveal(tester, find.text(label));
        await harness.tap(tester, find.text(label));
        expect(await harness.propertiesManager.onSetRole.loadOrNull(), role);
      }
    });
  });

  group('production', () {
    testWidgets('lists the meal, the wrap, the progress and what to bring, and opens the list', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.production);
      await need('Catering van', OcptElementCategory.vehicle, ids.secondSceneId);
      await need('Lunch boxes', OcptElementCategory.catering, ids.secondSceneId, quantity: '30');
      await need('Cravat', OcptElementCategory.costume, ids.secondSceneId);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      final schedule = await harness.projectsManager.scheduleService
          .loadSchedule(database: harness.database)
          .valueOrFail;
      expect(schedule.blocksByDayId[ids.dayId], hasLength(5));
      expect(find.textContaining(tr.onSetProdNextMeal('').trim()), findsOneWidget);
      expect(find.textContaining(tr.onSetProdWrap('').trim()), findsOneWidget);
      expect(find.text(tr.onSetProdNextTravel('')), findsNothing);
      expect(find.text(tr.onSetProdProgress(0, 3)), findsOneWidget);
      expect(find.text(tr.onSetProdToComplete(1)), findsNothing);
      expect(find.text(tr.onSetProdBringTitle), findsOneWidget);
      expect(find.text('Catering van'), findsOneWidget);
      expect(find.text('Lunch boxes'), findsOneWidget);
      expect(find.text(tr.onSetPrepQuantity('30')), findsOneWidget);
      expect(find.text('Cravat'), findsNothing);
      // The one gesture of the role is the photo.
      expect(find.text(tr.onSetContinuityPhoto), findsOneWidget);

      await harness.tap(tester, find.text(tr.onSetProdProgress(0, 3)));
      expect(find.text(tr.onSetNextUpTitle), findsWidgets);
      expect(find.text(tr.onSetNextUpEmpty), findsNothing);
    });

    testWidgets('counts the shots shot, alerts on those to complete and opens the list', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.production);
      final dayId = ids.dayId;
      await harness.seedTake(dayId, ids.shotIds.first);
      await harness.projectsManager.shotListService
          .updateShot(
            database: harness.database,
            shotId: ids.shotIds.first,
            status: const Value(OcptShotStatus.shot),
          )
          .okOrFail;
      await harness.projectsManager.shotListService
          .updateShot(
            database: harness.database,
            shotId: ids.shotIds[1],
            needsCheck: const Value(true),
          )
          .okOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetProdProgress(1, 3)), findsOneWidget);
      expect(find.text(tr.onSetProdToComplete(1)), findsOneWidget);

      await harness.tap(tester, find.text(tr.onSetProdToComplete(1)));
      expect(find.text(tr.onSetNextUpTitle), findsWidgets);
      expect(find.byIcon(Icons.circle), findsOneWidget);
    });

    testWidgets('says nothing is to bring, and drops the rows it has no data for', (tester) async {
      final ids = await seed(OcptOnSetRole.production, liveIndex: null);
      await need('Cravat', OcptElementCategory.costume, ids.firstSceneId);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetProdNothingToBring), findsOneWidget);
      expect(find.text('Cravat'), findsNothing);
      expect(find.textContaining(tr.onSetProdNextTravel('').trim()), findsNothing);
      // No shot is being shot: the photo gesture has nothing to be about.
      expect(find.text(tr.onSetContinuityPhoto), findsNothing);
    });

    testWidgets('says no sequence follows after the last shot of the day', (tester) async {
      await seed(OcptOnSetRole.production, liveIndex: 2);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetPrepNoSequence), findsOneWidget);
      expect(find.text(tr.onSetProdNothingToBring), findsNothing);
    });
  });

  group('costume, hair and make-up', () {
    testWidgets('lists each character of the next sequence with its costume and make-up', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.hairMakeUpCostume);
      await need(
        'Red coat',
        OcptElementCategory.costume,
        ids.secondSceneId,
        notes: 'Buttoned',
        roleId: ids.roleId,
      );
      await need(
        'Scar',
        OcptElementCategory.makeup,
        ids.secondSceneId,
        roleId: ids.roleId,
        quantity: '2',
      );
      await need('Crowd hats', OcptElementCategory.costume, ids.secondSceneId);
      await need('Sword', OcptElementCategory.prop, ids.secondSceneId);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.byType(OcptOnSetPrepSegments), findsOneWidget);
      expect(tester.getSize(find.byType(SegmentedButton<OcptOnSetPrepSegment>)).height, 48);
      expect(find.text(tr.onSetPrepSequenceTitle('2', 'EXT. GARDEN - NIGHT')), findsOneWidget);
      expect(find.text('Léa'), findsOneWidget);
      expect(find.text('Red coat'), findsOneWidget);
      expect(find.text('Buttoned'), findsOneWidget);
      expect(find.text('Scar'), findsOneWidget);
      expect(find.text(tr.onSetPrepQuantity('2')), findsOneWidget);
      expect(find.text(tr.onSetPrepWithoutCharacter), findsOneWidget);
      expect(find.text('Crowd hats'), findsOneWidget);
      expect(find.text('Sword'), findsNothing);
      expect(find.text(tr.onSetContinuityPhoto), findsOneWidget);
    });

    testWidgets('keeps the gap of the role column between two rows of a character', (tester) async {
      final ids = await seed(OcptOnSetRole.hairMakeUpCostume);
      await need('Night gown', OcptElementCategory.costume, ids.firstSceneId, roleId: ids.roleId);
      await need('Slippers', OcptElementCategory.costume, ids.firstSceneId, roleId: ids.roleId);
      await harness.mount(tester);

      final rows = find.byType(OcptOnSetPrepItemRow);
      expect(rows, findsNWidgets(2));
      expect(
        tester.getTopLeft(rows.last).dy - tester.getBottomLeft(rows.first).dy,
        OcptOnSetMetrics.touch.gap,
      );
    });

    testWidgets('keeps the gap of the role column between two rows of a present character', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.hairMakeUpCostume, liveIndex: 2);
      await need('Night gown', OcptElementCategory.costume, ids.secondSceneId, roleId: ids.roleId);
      await need('Slippers', OcptElementCategory.costume, ids.secondSceneId, roleId: ids.roleId);
      await harness.mount(tester);

      expect(find.text('Léa'), findsOneWidget);
      final rows = find.byType(OcptOnSetPrepItemRow);
      expect(rows, findsNWidgets(2));
      expect(
        tester.getTopLeft(rows.last).dy - tester.getBottomLeft(rows.first).dy,
        OcptOnSetMetrics.touch.gap,
      );
    });

    testWidgets('lists the costume of the sequence being shot first, marked as current', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.hairMakeUpCostume);
      await need('Night gown', OcptElementCategory.costume, ids.firstSceneId, roleId: ids.roleId);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetPrepCurrentSequence), findsOneWidget);
      expect(find.text(tr.onSetPrepSequenceTitle('1', 'INT. KITCHEN - DAY')), findsOneWidget);
      expect(find.text('Night gown'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(tr.onSetPrepSequenceTitle('1', 'INT. KITCHEN - DAY'))).dy,
        lessThan(
          tester.getTopLeft(find.text(tr.onSetPrepSequenceTitle('2', 'EXT. GARDEN - NIGHT'))).dy,
        ),
      );
    });

    testWidgets('shows the latest continuity photo of the character, which opens its viewer', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.hairMakeUpCostume);
      await need('Red coat', OcptElementCategory.costume, ids.secondSceneId, roleId: ids.roleId);
      await tester.runAsync(
        () => harness.projectsManager.onSetPhotosService
            .addPhoto(
              database: harness.database,
              projectFilePath: harness.projectsManager.currentProject!.path,
              photo: testEncodedPhoto()!,
              sceneId: ids.firstSceneId,
              topic: OcptOnSetTopic.costume,
              roleId: ids.roleId,
              caption: 'Scarf up',
            )
            .okOrFail,
      );
      // A later photo of a prop the character holds is not the department's.
      await tester.runAsync(
        () => harness.projectsManager.onSetPhotosService
            .addPhoto(
              database: harness.database,
              projectFilePath: harness.projectsManager.currentProject!.path,
              photo: testEncodedPhoto()!,
              sceneId: ids.firstSceneId,
              topic: OcptOnSetTopic.props,
              roleId: ids.roleId,
              caption: 'Rope in hand',
            )
            .okOrFail,
      );
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.byType(OcptOnSetPhotoTile), findsOneWidget);
      expect(find.text('Scarf up'), findsOneWidget);
      expect(find.text('Rope in hand'), findsNothing);

      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.tap(find.byType(OcptOnSetPhotoTile));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(OcptOnSetPhotoViewer), findsOneWidget);

      // Closing the viewer goes back to the body it was opened from, not to the continuity view.
      await tester.tap(find.byTooltip(tr.onSetSheetCloseTooltip));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(OcptOnSetPhotoViewer), findsNothing);
      expect(find.byType(OcptOnSetPhotoTile), findsOneWidget);
      expect(find.text('Red coat'), findsOneWidget);
    });

    testWidgets('says the breakdown holds nothing for a sequence with no costume or make-up', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.hairMakeUpCostume);
      await need('Sword', OcptElementCategory.prop, ids.secondSceneId);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      // The sequence being shot and the one that follows hold nothing.
      expect(find.text(tr.onSetPrepNoBreakdown), findsNWidgets(2));
      expect(find.text('Léa'), findsNothing);
    });

    testWidgets('keeps its segment, reads the continuity of the costume and the hair only', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.hairMakeUpCostume);
      final notes = harness.projectsManager.onSetNotesService;
      await notes
          .createNote(
            database: harness.database,
            sceneId: ids.firstSceneId,
            topic: OcptOnSetTopic.costume,
            body: 'Hat on the left',
          )
          .okOrFail;
      await notes
          .createNote(
            database: harness.database,
            sceneId: ids.firstSceneId,
            topic: OcptOnSetTopic.props,
            body: 'Mug on the table',
          )
          .okOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tap(tester, _segment(tr.onSetPrepSegmentContinuity));
      expect(find.byType(OcptOnSetContinuitySheet), findsOneWidget);
      expect(find.text('Hat on the left'), findsOneWidget);
      expect(find.text('Mug on the table'), findsNothing);
      expect(find.byTooltip(tr.onSetSheetCloseTooltip), findsNothing);
      expect(find.text(tr.onSetContinuityNote), findsNothing);

      // Opening the full continuity sheet and closing it leaves the segment where it was, and
      // writes nothing.
      await harness.tap(
        tester,
        find.descendant(
          of: find.byType(OcptOnSetBottomBar),
          matching: find.text(tr.onSetContinuityAccess),
        ),
      );
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
      expect(find.text('Hat on the left'), findsOneWidget);
      expect(await harness.readTakes(), isEmpty);
    });
  });

  testWidgets('costume, hair and make-up have no picture of the shot', (tester) async {
    final ids = await seed(OcptOnSetRole.hairMakeUpCostume);
    await harness.seedPanel(ids.shotIds.first);
    await harness.seedFloorPlan(ids.shotIds.first);
    await harness.mount(tester);

    expect(find.byType(OcptOnSetStoryboardStrip), findsNothing);
    expect(find.byType(OcptOnSetFloorPlan), findsNothing);
  });

  group('set, props and effects', () {
    testWidgets('lists the props, the set dressing, the vehicles, the animals and the equipment', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.setAndProps);
      await need('Sword', OcptElementCategory.prop, ids.secondSceneId, quantity: '3', notes: 'Old');
      await need('Curtains', OcptElementCategory.setDressing, ids.secondSceneId);
      await need('Horse', OcptElementCategory.animal, ids.secondSceneId);
      await need('Cravat', OcptElementCategory.costume, ids.secondSceneId);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetPrepSequenceTitle('2', 'EXT. GARDEN - NIGHT')), findsOneWidget);
      expect(find.text('Sword'), findsOneWidget);
      expect(find.text('Old'), findsOneWidget);
      expect(find.text(tr.onSetPrepQuantity('3')), findsOneWidget);
      expect(find.text('Curtains'), findsOneWidget);
      expect(find.text('Horse'), findsOneWidget);
      expect(find.text('Cravat'), findsNothing);
      expect(find.text(tr.onSetContinuityPhoto), findsOneWidget);
    });

    testWidgets('shows the pictures of the shot above the sequence being shot', (tester) async {
      final ids = await seed(OcptOnSetRole.setAndProps);
      await harness.seedPanel(ids.shotIds.first);
      await harness.seedFloorPlan(ids.shotIds.first);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      final now = tester.getTopLeft(find.text(tr.onSetPrepCurrentSequence)).dy;
      final strip = find.byType(OcptOnSetStoryboardStrip);
      final plan = find.byType(OcptOnSetFloorPlan);
      expect(tester.getBottomLeft(strip).dy, lessThan(tester.getTopLeft(plan).dy));
      expect(tester.getBottomLeft(plan).dy, lessThan(now));

      await harness.tap(tester, _segment(tr.onSetPrepSegmentContinuity));
      expect(strip, findsNothing);
      expect(plan, findsNothing);
    });

    testWidgets('has no picture while no shot is being shot', (tester) async {
      final ids = await seed(OcptOnSetRole.setAndProps, liveIndex: null);
      await harness.seedPanel(ids.shotIds.first);
      await harness.seedFloorPlan(ids.shotIds.first);
      await harness.mount(tester);

      expect(find.byType(OcptOnSetStoryboardStrip), findsNothing);
      expect(find.byType(OcptOnSetFloorPlan), findsNothing);
    });

    testWidgets('lists the prop of the sequence being shot first, marked as current', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.setAndProps);
      await need('Teapot', OcptElementCategory.prop, ids.firstSceneId);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetPrepCurrentSequence), findsOneWidget);
      expect(find.text('Teapot'), findsOneWidget);
    });

    testWidgets('keeps the gap of the role column between two rows of a sequence', (tester) async {
      final ids = await seed(OcptOnSetRole.setAndProps);
      await need('Teapot', OcptElementCategory.prop, ids.firstSceneId);
      await need('Teacup', OcptElementCategory.prop, ids.firstSceneId);
      await harness.mount(tester);

      final rows = find.byType(OcptOnSetPrepItemRow);
      expect(rows, findsNWidgets(2));
      expect(
        tester.getTopLeft(rows.last).dy - tester.getBottomLeft(rows.first).dy,
        OcptOnSetMetrics.touch.gap,
      );
    });

    testWidgets('says so when the sequence has no element, and when no sequence follows', (
      tester,
    ) async {
      await seed(OcptOnSetRole.setAndProps);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      // The sequence being shot and the one that follows hold nothing.
      expect(find.text(tr.onSetPrepNoBreakdown), findsNWidgets(2));
    });

    testWidgets('says no sequence follows after the last shot of the day', (tester) async {
      await seed(OcptOnSetRole.setAndProps, liveIndex: 2);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetPrepNoSequence), findsOneWidget);
    });

    testWidgets('reads the continuity of the props and the set, and keeps the segment unwritten', (
      tester,
    ) async {
      final ids = await seed(OcptOnSetRole.setAndProps);
      final notes = harness.projectsManager.onSetNotesService;
      await notes
          .createNote(
            database: harness.database,
            sceneId: ids.firstSceneId,
            topic: OcptOnSetTopic.setDressing,
            body: 'Curtains closed',
          )
          .okOrFail;
      await notes
          .createNote(
            database: harness.database,
            sceneId: ids.firstSceneId,
            topic: OcptOnSetTopic.hairMakeUp,
            body: 'Hair up',
          )
          .okOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tap(tester, _segment(tr.onSetPrepSegmentContinuity));
      expect(find.text('Curtains closed'), findsOneWidget);
      expect(find.text('Hair up'), findsNothing);

      // The choice is neither stored nor written: a fresh mount opens on the first segment.
      await tester.pumpWidget(const SizedBox.shrink());
      await harness.mount(tester);
      expect(find.text(tr.onSetProdBringTitle), findsNothing);
      expect(find.byType(OcptOnSetContinuitySheet), findsNothing);
      // The sequence being shot and the one that follows hold nothing.
      expect(find.text(tr.onSetPrepNoBreakdown), findsNWidgets(2));
    });
  });

  testWidgets('every target of the three bodies is 48, 56 or 64 high', (tester) async {
    final ids = await seed(OcptOnSetRole.production);
    await need('Sword', OcptElementCategory.prop, ids.secondSceneId);
    await need('Catering van', OcptElementCategory.vehicle, ids.secondSceneId);
    await need('Red coat', OcptElementCategory.costume, ids.secondSceneId, roleId: ids.roleId);
    await harness.mount(tester);

    for (final role in [
      OcptOnSetRole.production,
      OcptOnSetRole.hairMakeUpCostume,
      OcptOnSetRole.setAndProps,
    ]) {
      await harness.propertiesManager.onSetRole.store(role);
      await tester.pumpWidget(const SizedBox.shrink());
      await harness.mount(tester);
      final targets = find.descendant(
        of: find.byType(OcptOnSetView),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is FilledButton ||
              widget is OutlinedButton ||
              widget is TextButton ||
              widget is IconButton,
        ),
      );
      for (final element in targets.evaluate()) {
        final height = tester.getSize(find.byWidget(element.widget)).height;
        expect(const [48, 56, 64], contains(height), reason: '$role ${element.widget.runtimeType}');
      }
    }
  });
}
