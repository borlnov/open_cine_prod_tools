// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_breakdown_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_coverage_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of the breakdown service tags.
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> testDeviceId() async => "test-device";

  final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: testDeviceId);

  final elementsService = OcptElementsService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );

  final locationsService = OcptLocationsService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    floorPlanService: OcptFloorPlanService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      deviceId: testDeviceId,
      joinedProjects: _noneJoined,
    ),
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );

  final roleIndexService = OcptRoleIndexService(
    logger: const SilentLogger(),
    elementsService: elementsService,
    roleCandidatesService: OcptRoleCandidatesService(
      logger: const SilentLogger(),
      deviceId: testDeviceId,
    ),
    deviceId: testDeviceId,
  );

  final breakdownService = OcptBreakdownService(
    logger: const SilentLogger(),
    elementsService: elementsService,
    locationsService: locationsService,
    deviceId: testDeviceId,
  );

  const sceneIndexService = OcptSceneIndexService(logger: SilentLogger());

  final screenplayService = OcptScreenplayService(
    logger: const SilentLogger(),
    sceneIndexService: sceneIndexService,
    shotListService: OcptShotListService(
      logger: const SilentLogger(),
      roleIndexService: roleIndexService,
      storyboardService: OcptStoryboardService(
        logger: const SilentLogger(),
        assetsService: assetsService,
        deviceId: testDeviceId,
        joinedProjects: _noneJoined,
      ),
      floorPlanService: OcptFloorPlanService(
        logger: const SilentLogger(),
        assetsService: assetsService,
        deviceId: testDeviceId,
        joinedProjects: _noneJoined,
      ),
      deviceId: testDeviceId,
    ),
    shotCoverageService: OcptShotCoverageService(
      logger: const SilentLogger(),
      deviceId: testDeviceId,
    ),
    roleIndexService: roleIndexService,
    breakdownService: breakdownService,
    scheduleService: OcptScheduleService(logger: const SilentLogger(), deviceId: testDeviceId),
    deviceId: testDeviceId,
  );

  const screenplayId = "screenplay-1";

  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: screenplayId,
            title: "Draft",
            updatedAt: DateTime.now(),
          ),
        );
  });

  tearDown(() async {
    await database.close();
  });

  Future<List<OcptSceneRow>> readScenes() =>
      (database.select(database.ocptScenesTable)
            ..where((row) => row.isDeleted.equals(false))
            ..orderBy([(row) => OrderingTerm.asc(row.position)]))
          .get();

  /// Every live breakdown tag row.
  Future<List<OcptBreakdownTagRow>> readLiveTags() => (database.select(
    database.ocptBreakdownTagsTable,
  )..where((row) => row.isDeleted.equals(false))).get();

  Future<OcptBreakdownTagRow> readTag(String id) => (database.select(
    database.ocptBreakdownTagsTable,
  )..where((row) => row.id.equals(id))).getSingle();

  Future<List<OcptElementRow>> readLiveElements() => (database.select(
    database.ocptElementsTable,
  )..where((row) => row.isDeleted.equals(false))).get();

  Future<List<OcptSceneElementRow>> readLiveSceneElements() => (database.select(
    database.ocptSceneElementsTable,
  )..where((row) => row.isDeleted.equals(false))).get();

  Future<List<OcptSceneSetRow>> readLiveSceneSets() => (database.select(
    database.ocptSceneSetsTable,
  )..where((row) => row.isDeleted.equals(false))).get();

  Future<OcptSceneBreakdownRow?> readSceneBreakdown(String sceneId) => (database.select(
    database.ocptSceneBreakdownsTable,
  )..where((row) => row.sceneId.equals(sceneId))).getSingleOrNull();

  /// Saves [fountainText] as the screenplay's only content and returns its single resulting scene.
  Future<OcptSceneRow> saveSingleScene(String fountainText) async {
    await screenplayService
        .saveScreenplayText(
          database: database,
          screenplayId: screenplayId,
          fountainText: fountainText,
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
    return (await readScenes()).single;
  }

  /// Creates a role of screenplay [screenplayId], returning its id — a stand-in target for the
  /// tests that tag a role, since [OcptRoleIndexService.reconcile] is out of scope here.
  Future<String> createRole() => roleIndexService
      .addRole(
        database: database,
        screenplayId: screenplayId,
        name: "LÉA",
        kind: OcptRoleKind.silent,
      )
      .valueOrFail;

  /// Creates a location and a set inside it, returning the set's id.
  Future<String> createSet() async {
    final locationId = (await locationsService
        .createLocation(database: database, name: "House")
        .valueOrFail);
    return locationsService
        .createSet(database: database, locationId: locationId, name: "Kitchen")
        .valueOrFail;
  }

  group("createTag", () {
    test("writes the element column for an element target, leaving role/set null", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final elementId = (await elementsService
          .createElement(
            database: database,
            name: "Desk lamp",
            category: OcptElementCategory.prop,
            sourceKind: OcptElementSourceKind.owned,
          )
          .valueOrFail);

      final tagId = (await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.element,
            targetId: elementId,
          )
          .valueOrFail);

      final tag = await readTag(tagId);
      expect(tag.targetKind, OcptBreakdownTargetKind.element);
      expect(tag.elementId, elementId);
      expect(tag.roleId, isNull);
      expect(tag.setId, isNull);
      expect(await readLiveTags(), [tag]);
    });

    test("writes the role column for a role target, leaving element/set null", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final roleId = await createRole();

      final tagId = (await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .valueOrFail);

      final tag = await readTag(tagId);
      expect(tag.targetKind, OcptBreakdownTargetKind.role);
      expect(tag.roleId, roleId);
      expect(tag.elementId, isNull);
      expect(tag.setId, isNull);
    });

    test("writes the set column for a set target, leaving element/role null", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final setId = await createSet();

      final tagId = (await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.set,
            targetId: setId,
          )
          .valueOrFail);

      final tag = await readTag(tagId);
      expect(tag.targetKind, OcptBreakdownTargetKind.set);
      expect(tag.setId, setId);
      expect(tag.elementId, isNull);
      expect(tag.roleId, isNull);
    });

    test("ensures the scene_elements link for an element target", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final elementId = (await elementsService
          .createElement(
            database: database,
            name: "Desk lamp",
            category: OcptElementCategory.prop,
            sourceKind: OcptElementSourceKind.owned,
          )
          .valueOrFail);

      await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.element,
            targetId: elementId,
          )
          .maybeValueOrFail;

      final links = await readLiveSceneElements();
      expect(links, hasLength(1));
      expect(links.single.sceneId, scene.id);
      expect(links.single.elementId, elementId);
      expect(await readLiveSceneSets(), isEmpty);
    });

    test("ensures the scene_sets link for a set target", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final setId = await createSet();

      await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.set,
            targetId: setId,
          )
          .maybeValueOrFail;

      final links = await readLiveSceneSets();
      expect(links, hasLength(1));
      expect(links.single.sceneId, scene.id);
      expect(links.single.setId, setId);
      expect(await readLiveSceneElements(), isEmpty);
    });

    test("a role target creates neither a scene_elements nor a scene_sets link", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final roleId = await createRole();

      await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .maybeValueOrFail;

      expect(await readLiveSceneElements(), isEmpty);
      expect(await readLiveSceneSets(), isEmpty);
    });

    test("refuses a range overlapping a live tag of the same scene, writing nothing", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one two three four five.\n");
      final sceneText = (await database.select(database.ocptScreenplaysTable).getSingle())
          .fountainText
          .substring(scene.charStart, scene.charEnd);
      final roleId = await createRole();

      final twoStart = sceneText.indexOf("two");
      final threeEnd = sceneText.indexOf("three") + "three".length;
      await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: twoStart,
            endOffset: threeEnd,
            taggedText: sceneText.substring(twoStart, threeEnd),
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .maybeValueOrFail;
      expect(await readLiveTags(), hasLength(1));

      // "three four" overlaps the "two three" tag already there.
      final threeStart = sceneText.indexOf("three");
      final fourEnd = sceneText.indexOf("four") + "four".length;
      final refused = await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: threeStart,
            endOffset: fourEnd,
            taggedText: sceneText.substring(threeStart, fourEnd),
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .maybeValueOrFail;

      expect(refused, isNull);
      expect(await readLiveTags(), hasLength(1));
    });

    test("accepts a range that only touches an existing tag end to end", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one two three.\n");
      final sceneText = (await database.select(database.ocptScreenplaysTable).getSingle())
          .fountainText
          .substring(scene.charStart, scene.charEnd);
      final roleId = await createRole();

      final oneStart = sceneText.indexOf("one");
      final oneEnd = oneStart + "one".length;
      await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: oneStart,
            endOffset: oneEnd,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .maybeValueOrFail;

      // "two" starts exactly where "one" ends (through the space): touching, not overlapping.
      final twoStart = sceneText.indexOf("two");
      final twoEnd = twoStart + "two".length;
      final secondTagId = await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: oneEnd,
            endOffset: twoEnd,
            taggedText: sceneText.substring(oneEnd, twoEnd),
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .maybeValueOrFail;

      expect(secondTagId, isNotNull);
      expect(await readLiveTags(), hasLength(2));
    });

    test("answers a database error and writes nothing for a malformed range", () async {
      for (final (start, end) in [(5, 5), (-1, 3)]) {
        final created = await breakdownService.createTag(
          database: database,
          sceneId: "scene-1",
          startOffset: start,
          endOffset: end,
          taggedText: "never read",
          targetKind: OcptBreakdownTargetKind.role,
          targetId: "role-1",
        );

        expect(created.status, OcptDatabaseStatus.databaseError);
      }
      expect(await readLiveTags(), isEmpty);
    });
  });

  group("deleteTag", () {
    test("tombstones the tag and leaves the scene_elements link alone", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final elementId = (await elementsService
          .createElement(
            database: database,
            name: "Desk lamp",
            category: OcptElementCategory.prop,
            sourceKind: OcptElementSourceKind.owned,
          )
          .valueOrFail);
      final tagId = (await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            targetKind: OcptBreakdownTargetKind.element,
            targetId: elementId,
          )
          .valueOrFail);

      await breakdownService.deleteTag(database: database, tagId: tagId).okOrFail;

      final tag = await readTag(tagId);
      expect(tag.isDeleted, isTrue);

      final links = await readLiveSceneElements();
      expect(links, hasLength(1));
      expect(links.single.elementId, elementId);
    });
  });

  group("clearTagNeedsCheck", () {
    test("clears the flag alone, leaving the offsets exactly where they are", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one two.\n");
      final sceneText = (await database.select(database.ocptScreenplaysTable).getSingle())
          .fountainText
          .substring(scene.charStart, scene.charEnd);
      final roleId = await createRole();
      final start = sceneText.indexOf("two");
      final tagId = (await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: start,
            endOffset: start + "two".length,
            taggedText: "two",
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .valueOrFail);

      const newText = "INT. HOUSE - DAY\n\nAction one FOUR.\n";
      await screenplayService
          .saveScreenplayText(
            database: database,
            screenplayId: screenplayId,
            fountainText: newText,
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;
      await breakdownService.reconcileTags(
        database: database,
        screenplayId: screenplayId,
        currentFountainText: newText,
        stamps: null,
      );
      expect((await readTag(tagId)).needsCheck, isTrue);

      await breakdownService.clearTagNeedsCheck(database: database, tagId: tagId).okOrFail;

      final tag = await readTag(tagId);
      expect(tag.needsCheck, isFalse);
      expect(tag.startOffset, start);
      expect(tag.endOffset, start + "two".length);
    });
  });

  group("createElementAndTag", () {
    test("mints the element with a generated code and toFind status, and tags it", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");

      final result = await breakdownService
          .createElementAndTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            name: "Desk lamp",
            category: OcptElementCategory.prop,
            sourceKind: OcptElementSourceKind.owned,
          )
          .maybeValueOrFail;

      expect(result, isNotNull);
      final element = (await readLiveElements()).singleWhere((row) => row.id == result!.elementId);
      expect(element.name, "Desk lamp");
      expect(element.code, isNotEmpty);
      expect(element.status, OcptElementStatus.toFind);

      final tag = await readTag(result!.tagId);
      expect(tag.targetKind, OcptBreakdownTargetKind.element);
      expect(tag.elementId, result.elementId);

      expect(await readLiveSceneElements(), hasLength(1));
    });

    test(
      "rolls both writes back when the tag half is refused, leaving no orphan element",
      () async {
        final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one two three.\n");
        final sceneText = (await database.select(database.ocptScreenplaysTable).getSingle())
            .fountainText
            .substring(scene.charStart, scene.charEnd);
        final roleId = await createRole();

        // Occupy the whole range with an existing tag first, so the popover's own attempt overlaps.
        final start = sceneText.indexOf("one");
        final end = sceneText.indexOf("three") + "three".length;
        await breakdownService
            .createTag(
              database: database,
              sceneId: scene.id,
              startOffset: start,
              endOffset: end,
              taggedText: sceneText.substring(start, end),
              targetKind: OcptBreakdownTargetKind.role,
              targetId: roleId,
            )
            .maybeValueOrFail;
        final elementsBefore = await readLiveElements();

        final result = await breakdownService
            .createElementAndTag(
              database: database,
              sceneId: scene.id,
              startOffset: start,
              endOffset: end,
              taggedText: sceneText.substring(start, end),
              name: "Desk lamp",
              category: OcptElementCategory.prop,
              sourceKind: OcptElementSourceKind.owned,
            )
            .maybeValueOrFail;

        expect(result, isNull);
        expect(await readLiveElements(), elementsBefore);
        expect(await readLiveTags(), hasLength(1));
      },
    );
  });

  group("createSetAndTag", () {
    test("mints the set inside the location given, tags it and ensures the link", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");
      final locationId = (await locationsService
          .createLocation(database: database, name: "Maison des Martin")
          .valueOrFail);

      final result = await breakdownService
          .createSetAndTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            name: "Cuisine",
            locationId: locationId,
          )
          .maybeValueOrFail;

      expect(result, isNotNull);
      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.single.sets.single.id, result!.setId);
      expect(locations.single.sets.single.name, "Cuisine");

      final tag = await readTag(result.tagId);
      expect(tag.targetKind, OcptBreakdownTargetKind.set);
      expect(tag.setId, result.setId);

      expect(await readLiveSceneSets(), hasLength(1));
    });

    test("mints a location of its own, named after the set, when given none", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");

      final result = await breakdownService
          .createSetAndTag(
            database: database,
            sceneId: scene.id,
            startOffset: 0,
            endOffset: 3,
            taggedText: "one",
            name: "Cuisine",
          )
          .maybeValueOrFail;

      expect(result, isNotNull);
      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.single.name, "Cuisine");
      expect(locations.single.sets.single.id, result!.setId);
    });

    test("rolls every write back when the tag half is refused", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one two three.\n");
      final sceneText = (await database.select(database.ocptScreenplaysTable).getSingle())
          .fountainText
          .substring(scene.charStart, scene.charEnd);
      final roleId = await createRole();

      // Occupy the whole range first, so the creation's own tag overlaps and is refused.
      final start = sceneText.indexOf("one");
      final end = sceneText.indexOf("three") + "three".length;
      await breakdownService
          .createTag(
            database: database,
            sceneId: scene.id,
            startOffset: start,
            endOffset: end,
            taggedText: sceneText.substring(start, end),
            targetKind: OcptBreakdownTargetKind.role,
            targetId: roleId,
          )
          .maybeValueOrFail;

      final result = await breakdownService
          .createSetAndTag(
            database: database,
            sceneId: scene.id,
            startOffset: start,
            endOffset: end,
            taggedText: sceneText.substring(start, end),
            name: "Cuisine",
          )
          .maybeValueOrFail;

      expect(result, isNull);
      // Neither the set nor the location minted to hold it survives the tag that was their point.
      expect(
        await locationsService
            .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
            .valueOrFail,
        isEmpty,
      );
      expect(await readLiveTags(), hasLength(1));
    });
  });

  group("updateSceneBreakdown", () {
    test(
      "creates the row on first write, updates it on the second without duplicating it",
      () async {
        final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");

        await breakdownService
            .updateSceneBreakdown(
              database: database,
              sceneId: scene.id,
              status: const Value(OcptBreakdownSceneStatus.inProgress),
            )
            .okOrFail;

        final firstWrite = await readSceneBreakdown(scene.id);
        expect(firstWrite, isNotNull);
        expect(firstWrite!.status, OcptBreakdownSceneStatus.inProgress);
        expect(firstWrite.notes, isEmpty);

        await breakdownService
            .updateSceneBreakdown(
              database: database,
              sceneId: scene.id,
              notes: const Value("Needs a period lamp"),
            )
            .okOrFail;

        final allRows = await database.select(database.ocptSceneBreakdownsTable).get();
        expect(allRows, hasLength(1));
        expect(allRows.single.id, firstWrite.id);
        expect(allRows.single.status, OcptBreakdownSceneStatus.inProgress);
        expect(allRows.single.notes, "Needs a period lamp");
      },
    );

    test("revives a tombstoned row instead of duplicating it", () async {
      final scene = await saveSingleScene("INT. HOUSE - DAY\n\nAction one.\n");

      await breakdownService
          .updateSceneBreakdown(
            database: database,
            sceneId: scene.id,
            notes: const Value("Old notes"),
          )
          .okOrFail;
      final original = (await readSceneBreakdown(scene.id))!;

      await (database.update(database.ocptSceneBreakdownsTable)
            ..where((table) => table.id.equals(original.id)))
          .write(const OcptSceneBreakdownsTableCompanion(isDeleted: Value(true)));

      await breakdownService
          .updateSceneBreakdown(
            database: database,
            sceneId: scene.id,
            status: const Value(OcptBreakdownSceneStatus.done),
          )
          .okOrFail;

      final allRows = await database.select(database.ocptSceneBreakdownsTable).get();
      expect(allRows, hasLength(1));
      expect(allRows.single.id, original.id);
      expect(allRows.single.isDeleted, isFalse);
      expect(allRows.single.status, OcptBreakdownSceneStatus.done);
      // Notes were not passed on the reviving call, so the value the row already held survives.
      expect(allRows.single.notes, "Old notes");
    });
  });

  group("loadTags / loadSceneBreakdowns", () {
    test(
      "filter tombstones and rows whose scene is tombstoned, ordering tags by scene then offset",
      () async {
        await screenplayService
            .saveScreenplayText(
              database: database,
              screenplayId: screenplayId,
              fountainText: '''
INT. HOUSE - DAY

Action one two.

EXT. STREET - NIGHT

Action three four.
''',
              snapshotReason: OcptSnapshotReason.manual,
            )
            .okOrFail;
        final scenes = await readScenes();
        final houseScene = scenes.firstWhere((row) => row.heading == "INT. HOUSE - DAY");
        final streetScene = scenes.firstWhere((row) => row.heading == "EXT. STREET - NIGHT");
        final fountainText =
            (await database.select(database.ocptScreenplaysTable).getSingle()).fountainText;
        final houseText = fountainText.substring(houseScene.charStart, houseScene.charEnd);
        final roleId = await createRole();

        final streetTagId = (await breakdownService
            .createTag(
              database: database,
              sceneId: streetScene.id,
              startOffset: 0,
              endOffset: 3,
              taggedText: "Act",
              targetKind: OcptBreakdownTargetKind.role,
              targetId: roleId,
            )
            .valueOrFail);
        final oneStart = houseText.indexOf("one");
        final houseTagLateId = (await breakdownService
            .createTag(
              database: database,
              sceneId: houseScene.id,
              startOffset: oneStart,
              endOffset: oneStart + "one".length,
              taggedText: "one",
              targetKind: OcptBreakdownTargetKind.role,
              targetId: roleId,
            )
            .valueOrFail);
        final houseTagEarlyId = (await breakdownService
            .createTag(
              database: database,
              sceneId: houseScene.id,
              startOffset: 0,
              endOffset: 3,
              taggedText: "INT",
              targetKind: OcptBreakdownTargetKind.role,
              targetId: roleId,
            )
            .valueOrFail);
        // A tombstoned tag must not appear in loadTags at all.
        final twoStart = houseText.indexOf("two");
        final removedTagId = (await breakdownService
            .createTag(
              database: database,
              sceneId: houseScene.id,
              startOffset: twoStart,
              endOffset: twoStart + "two".length,
              taggedText: "two",
              targetKind: OcptBreakdownTargetKind.role,
              targetId: roleId,
            )
            .valueOrFail);
        await breakdownService.deleteTag(database: database, tagId: removedTagId).okOrFail;

        await breakdownService
            .updateSceneBreakdown(
              database: database,
              sceneId: streetScene.id,
              status: const Value(OcptBreakdownSceneStatus.done),
            )
            .okOrFail;
        await breakdownService
            .updateSceneBreakdown(
              database: database,
              sceneId: houseScene.id,
              status: const Value(OcptBreakdownSceneStatus.inProgress),
            )
            .okOrFail;

        // Tombstone the street scene directly, as a fresh reconciliation would.
        await (database.update(database.ocptScenesTable)
              ..where((table) => table.id.equals(streetScene.id)))
            .write(const OcptScenesTableCompanion(isDeleted: Value(true)));

        final tags = await breakdownService
            .loadTags(database: database, screenplayId: screenplayId)
            .valueOrFail;
        expect(tags.map((row) => row.id), [houseTagEarlyId, houseTagLateId]);
        expect(tags.any((row) => row.id == streetTagId), isFalse);
        expect(tags.any((row) => row.id == removedTagId), isFalse);

        final sceneBreakdowns = await breakdownService
            .loadSceneBreakdowns(database: database, screenplayId: screenplayId)
            .valueOrFail;
        expect(sceneBreakdowns.map((row) => row.sceneId), [houseScene.id]);
      },
    );
  });
}
