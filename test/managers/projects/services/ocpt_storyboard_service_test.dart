// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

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
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_coverage_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_kind.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import '../../../on_set_photo_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// The fixed device id every stamp this file's writes carry.
const _deviceId = "device-1";

/// Answer with the fixed device id.
Future<String> _testDeviceId() async => _deviceId;

/// Run the tests of [OcptStoryboardService].
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const assetsService = OcptAssetsService(logger: SilentLogger(), deviceId: _testDeviceId);
  const storyboardService = OcptStoryboardService(
    logger: SilentLogger(),
    assetsService: assetsService,
    deviceId: _testDeviceId,
    joinedProjects: _noneJoined,
  );
  const elementsService = OcptElementsService(
    logger: SilentLogger(),
    assetsService: assetsService,
    deviceId: _testDeviceId,
    joinedProjects: _noneJoined,
  );
  const locationsService = OcptLocationsService(
    logger: SilentLogger(),
    assetsService: assetsService,
    floorPlanService: OcptFloorPlanService(
      logger: SilentLogger(),
      assetsService: assetsService,
      deviceId: _testDeviceId,
      joinedProjects: _noneJoined,
    ),
    deviceId: _testDeviceId,
    joinedProjects: _noneJoined,
  );
  const roleIndexService = OcptRoleIndexService(
    logger: SilentLogger(),
    elementsService: elementsService,
    roleCandidatesService: OcptRoleCandidatesService(
      logger: SilentLogger(),
      deviceId: _testDeviceId,
    ),
    deviceId: _testDeviceId,
  );
  const shotListService = OcptShotListService(
    logger: SilentLogger(),
    roleIndexService: roleIndexService,
    storyboardService: storyboardService,
    floorPlanService: OcptFloorPlanService(
      logger: SilentLogger(),
      assetsService: assetsService,
      deviceId: _testDeviceId,
      joinedProjects: _noneJoined,
    ),
    deviceId: _testDeviceId,
  );
  const screenplayService = OcptScreenplayService(
    logger: SilentLogger(),
    sceneIndexService: OcptSceneIndexService(logger: SilentLogger()),
    shotListService: shotListService,
    shotCoverageService: OcptShotCoverageService(logger: SilentLogger(), deviceId: _testDeviceId),
    roleIndexService: roleIndexService,
    breakdownService: OcptBreakdownService(
      logger: SilentLogger(),
      elementsService: elementsService,
      locationsService: locationsService,
      deviceId: _testDeviceId,
    ),
    scheduleService: OcptScheduleService(logger: SilentLogger(), deviceId: _testDeviceId),
    deviceId: _testDeviceId,
  );
  const screenplayId = "screenplay-1";

  late OcptProjectDatabase database;

  late Directory projectDirectory;

  late String projectFilePath;

  setUp(() async {
    projectDirectory = await Directory.systemTemp.createTemp("ocpt_owned_image_test_");
    projectFilePath = p.join(projectDirectory.path, "movie.ocpt");
  });

  tearDown(() => projectDirectory.delete(recursive: true));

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

  /// Saves a one-scene screenplay and returns the fresh shot id created inside it, ready for a
  /// panel to be attached to.
  Future<String> seedShot() async {
    await screenplayService
        .saveScreenplayText(
          database: database,
          screenplayId: screenplayId,
          fountainText: '''
INT. HOUSE - DAY

Action.
''',
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
    final scene = await (database.select(
      database.ocptScenesTable,
    )..where((row) => row.isDeleted.equals(false))).getSingle();

    return shotListService
        .createShot(database: database, screenplayId: screenplayId, sceneId: scene.id)
        .valueOrFail;
  }

  Future<List<OcptStoryboardPanelRow>> readPanels() => (database.select(
    database.ocptStoryboardPanelsTable,
  )..where((row) => row.isDeleted.equals(false))).get();

  Future<List<OcptStoryboardPanelRow>> readPanelsIncludingTombstones() =>
      database.select(database.ocptStoryboardPanelsTable).get();

  Future<List<OcptStoryboardAnnotationRow>> readAnnotations() => (database.select(
    database.ocptStoryboardAnnotationsTable,
  )..where((row) => row.isDeleted.equals(false))).get();

  Future<List<OcptAssetRow>> readLiveAssets() => (database.select(
    database.ocptAssetsTable,
  )..where((row) => row.isDeleted.equals(false))).get();

  group("loadStoryboard", () {
    test("returns an empty snapshot for a screenplay with no shots", () async {
      final snapshot = await storyboardService
          .loadStoryboard(
            database: database,
            screenplayId: screenplayId,
            projectFilePath: projectFilePath,
          )
          .valueOrFail;

      expect(snapshot.panelsByShotId, isEmpty);
    });

    test("groups live panels by shot, in sortKey order, with their annotations attached", () async {
      final shotId = await seedShot();
      final firstId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      final secondId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      await storyboardService
          .addAnnotation(
            database: database,
            panelId: firstId,
            kind: OcptStoryboardAnnotationKind.label,
            x1: 0.5,
            y1: 0.5,
            text: "note",
          )
          .maybeValueOrFail;

      final snapshot = await storyboardService
          .loadStoryboard(
            database: database,
            screenplayId: screenplayId,
            projectFilePath: projectFilePath,
          )
          .valueOrFail;

      final panels = snapshot.panelsOfShot(shotId);
      expect(panels.map((panel) => panel.id), [firstId, secondId]);
      expect(panels.first.annotations, hasLength(1));
      expect(panels.first.annotations.single.text, "note");
      expect(panels.last.annotations, isEmpty);
    });

    test("resolves a panel's image path off its asset row, null while it has none", () async {
      final shotId = await seedShot();
      final panelId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);

      final beforeImport = await storyboardService
          .loadStoryboard(
            database: database,
            screenplayId: screenplayId,
            projectFilePath: projectFilePath,
          )
          .valueOrFail;
      expect(beforeImport.panelsOfShot(shotId).single.imagePath, isNull);

      await storyboardService
          .replacePanelImage(
            database: database,
            panelId: panelId,
            projectFilePath: projectFilePath,
            image: testEncodedPhoto()!,
            label: "frame.jpg",
          )
          .okOrFail;

      final afterImport = await storyboardService
          .loadStoryboard(
            database: database,
            screenplayId: screenplayId,
            projectFilePath: projectFilePath,
          )
          .valueOrFail;
      final asset = (await readLiveAssets()).single;
      final panel = afterImport.panelsOfShot(shotId).single;
      expect(panel.imagePath, ocptAssetLocalPathOf(projectFilePath, asset.path));
      expect(panel.imageFiles!.isImageOnDevice, isTrue);
      expect(panel.imageFiles!.isThumbnailOnDevice, isTrue);
    });
  });

  group("addPanel", () {
    test("appends a panel after the shot's current last one", () async {
      final shotId = await seedShot();
      final firstId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      final secondId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);

      final panels = await (database.select(
        database.ocptStoryboardPanelsTable,
      )..orderBy([(row) => OrderingTerm.asc(row.sortKey)])).get();
      expect(panels.map((row) => row.id), [firstId, secondId]);
      expect(panels.every((row) => row.imageAssetId == null), isTrue);
    });
  });

  group("replacePanelImage", () {
    test("writes no file for a panel that is not there", () async {
      final written = await storyboardService.replacePanelImage(
        database: database,
        panelId: "no-such-panel",
        projectFilePath: projectFilePath,
        image: testEncodedPhoto()!,
        label: "frame.jpg",
      );

      expect(written.value, isNull);
      expect(Directory(p.join(p.dirname(projectFilePath), "assets")).existsSync(), isFalse);
    });

    test("mints a fresh asset on first import and re-points imageAssetId", () async {
      final shotId = await seedShot();
      final panelId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);

      await storyboardService
          .replacePanelImage(
            database: database,
            panelId: panelId,
            projectFilePath: projectFilePath,
            image: testEncodedPhoto()!,
            label: "frame.jpg",
          )
          .okOrFail;

      final panel = (await readPanels()).single;
      expect(panel.imageAssetId, isNotNull);

      final assets = await readLiveAssets();
      expect(assets, hasLength(1));
      expect(assets.single.id, panel.imageAssetId);
      expect(assets.single.kind, OcptAssetKind.storyboardPanelImage);

      final image = testEncodedPhoto()!;
      final asset = assets.single;
      expect(
        asset.path,
        ocptOwnedImageRelativePath(assetId: asset.id, contentDigest: image.contentDigest),
      );
      expect(asset.label, "frame.jpg");
      expect(asset.contentDigest, image.contentDigest);
      expect(asset.thumbnailDigest, image.thumbnailDigest);
      expect(asset.byteLength, image.imageBytes.length);
      final imageFile = File(ocptAssetLocalPathOf(projectFilePath, asset.path));
      expect(await imageFile.readAsBytes(), image.imageBytes);
      final thumbnailFile = File(
        ocptAssetLocalPathOf(projectFilePath, ocptOwnedImageThumbnailPathOf(asset.path)),
      );
      expect(await thumbnailFile.readAsBytes(), image.thumbnailBytes);
    });

    test(
      "tombstones the previous image asset and mints a new one, keeping the panel's own id",
      () async {
        final shotId = await seedShot();
        final panelId = (await storyboardService
            .addPanel(database: database, shotId: shotId)
            .valueOrFail);

        await storyboardService
            .replacePanelImage(
              database: database,
              panelId: panelId,
              projectFilePath: projectFilePath,
              image: testEncodedPhoto()!,
              label: "frame.jpg",
            )
            .okOrFail;
        final firstAssetId = (await readPanels()).single.imageAssetId!;

        await storyboardService
            .replacePanelImage(
              database: database,
              panelId: panelId,
              projectFilePath: projectFilePath,
              image: testEncodedPhoto()!,
              label: "frame.jpg",
            )
            .okOrFail;

        final panel = (await readPanels()).single;
        expect(panel.id, panelId);
        expect(panel.imageAssetId, isNot(firstAssetId));

        final liveAssets = await readLiveAssets();
        expect(liveAssets, hasLength(1));
        expect(liveAssets.single.path, startsWith("assets/${panel.imageAssetId}/"));

        final allAssets = await database.select(database.ocptAssetsTable).get();
        final tombstoned = allAssets.singleWhere((row) => row.id == firstAssetId);
        expect(tombstoned.isDeleted, isTrue);
      },
    );
  });

  group("reorderPanel", () {
    test("moves a panel by writing exactly one row", () async {
      final shotId = await seedShot();
      final firstId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      final secondId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      final thirdId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);

      final sortKeysBefore = {for (final row in await readPanels()) row.id: row.sortKey};

      await storyboardService
          .reorderPanel(database: database, panelId: thirdId, newPosition: 0)
          .okOrFail;

      final panels = await readPanels();
      final sortKeysAfter = {for (final row in panels) row.id: row.sortKey};

      expect(sortKeysAfter[firstId], sortKeysBefore[firstId]);
      expect(sortKeysAfter[secondId], sortKeysBefore[secondId]);
      expect(sortKeysAfter[thirdId], isNot(sortKeysBefore[thirdId]));

      final orderedIds = (panels..sort((a, b) => a.sortKey.compareTo(b.sortKey))).map(
        (row) => row.id,
      );
      expect(orderedIds, [thirdId, firstId, secondId]);
    });
  });

  group("updatePanelComment", () {
    test("updates only the comment", () async {
      final shotId = await seedShot();
      final panelId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);

      await storyboardService
          .updatePanelComment(database: database, panelId: panelId, comment: "dolly in slowly")
          .okOrFail;

      final panel = (await readPanels()).single;
      expect(panel.comment, "dolly in slowly");
    });
  });

  group("deletePanel", () {
    test("tombstones the panel, its annotations and its image asset in one go", () async {
      final shotId = await seedShot();
      final panelId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      await storyboardService
          .replacePanelImage(
            database: database,
            panelId: panelId,
            projectFilePath: projectFilePath,
            image: testEncodedPhoto()!,
            label: "frame.jpg",
          )
          .okOrFail;
      final assetId = (await readPanels()).single.imageAssetId!;
      await storyboardService
          .addAnnotation(
            database: database,
            panelId: panelId,
            kind: OcptStoryboardAnnotationKind.label,
            x1: 0.2,
            y1: 0.2,
            text: "note",
          )
          .maybeValueOrFail;

      await storyboardService.deletePanel(database: database, panelId: panelId).okOrFail;

      expect(await readPanels(), isEmpty);
      expect(await readAnnotations(), isEmpty);

      final tombstonedPanel = (await readPanelsIncludingTombstones()).single;
      expect(tombstonedPanel.isDeleted, isTrue);

      final asset = await (database.select(
        database.ocptAssetsTable,
      )..where((row) => row.id.equals(assetId))).getSingle();
      expect(asset.isDeleted, isTrue);
    });
  });

  group("annotations", () {
    test("addAnnotation appends and updateAnnotation changes geometry/text", () async {
      final shotId = await seedShot();
      final panelId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      final annotationId = (await storyboardService
          .addAnnotation(
            database: database,
            panelId: panelId,
            kind: OcptStoryboardAnnotationKind.movementArrow,
            x1: 0.1,
            y1: 0.1,
            x2: 0.4,
            y2: 0.4,
          )
          .valueOrFail);

      await storyboardService
          .updateAnnotation(
            database: database,
            annotationId: annotationId,
            x2: const Value(0.9),
            text: const Value("dolly in"),
          )
          .okOrFail;

      final annotation = (await readAnnotations()).single;
      expect(annotation.x1, 0.1);
      expect(annotation.x2, 0.9);
      expect(annotation.labelText, "dolly in");
    });

    test("deleteAnnotation tombstones it", () async {
      final shotId = await seedShot();
      final panelId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      final annotationId = (await storyboardService
          .addAnnotation(
            database: database,
            panelId: panelId,
            kind: OcptStoryboardAnnotationKind.label,
            x1: 0.5,
            y1: 0.5,
            text: "note",
          )
          .valueOrFail);

      await storyboardService
          .deleteAnnotation(database: database, annotationId: annotationId)
          .okOrFail;

      expect(await readAnnotations(), isEmpty);
    });
  });

  group("tombstonePanelsOfShot", () {
    test("tombstones every panel of the shot, its annotations and its image asset", () async {
      final shotId = await seedShot();
      final panelId = (await storyboardService
          .addPanel(database: database, shotId: shotId)
          .valueOrFail);
      await storyboardService
          .replacePanelImage(
            database: database,
            panelId: panelId,
            projectFilePath: projectFilePath,
            image: testEncodedPhoto()!,
            label: "frame.jpg",
          )
          .okOrFail;
      final assetId = (await readPanels()).single.imageAssetId!;
      await storyboardService
          .addAnnotation(
            database: database,
            panelId: panelId,
            kind: OcptStoryboardAnnotationKind.label,
            x1: 0.5,
            y1: 0.5,
            text: "note",
          )
          .maybeValueOrFail;

      await database.transaction(() async {
        final stamps = await OcptRowStampService.seed(database: database, deviceId: _deviceId);
        await storyboardService.tombstonePanelsOfShot(
          database: database,
          shotId: shotId,
          stamps: stamps,
        );
        await stamps.flush(database);
      });

      expect(await readPanels(), isEmpty);
      expect(await readAnnotations(), isEmpty);
      final asset = await (database.select(
        database.ocptAssetsTable,
      )..where((row) => row.id.equals(assetId))).getSingle();
      expect(asset.isDeleted, isTrue);
    });
  });
}
