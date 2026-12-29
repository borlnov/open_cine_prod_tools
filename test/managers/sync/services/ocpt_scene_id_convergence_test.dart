// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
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
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_screenplay_merge_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Two replicas of one shared project — the second a byte copy of the first, exactly what joining
/// through a snapshot hands it — checking that a scene written on one replica after the share is
/// known by the same id on both, since every synchronised table hanging off a scene (`shots`,
/// `shot_coverages`, the breakdown, the schedule's blocks) names it by that id.
void main() {
  // The screenplay merge service's own "no common base" warning logs through appLogger(), which
  // requires a global manager instance to be set.
  setUpAll(() => OcptGlobalManager.instance);

  const screenplayId = 'screenplay-1';
  const relayId = 'relay-1';
  const newHeading = 'INT. GARAGE - NIGHT';

  const originalText = 'INT. HOUSE - DAY\n\nAction one.\n\nEXT. STREET - NIGHT\n\nAction two.';
  const extendedText = '$originalText\n\n$newHeading\n\nAction three.';

  /// A "device": the screenplay and shot list services and the changeset engine, every write
  /// stamped as [deviceId]'s own, as one app instance bound to one device id builds them.
  ({
    OcptScreenplayService screenplayService,
    OcptShotListService shotListService,
    OcptChangesetService changesetService,
  })
  buildDevice(String deviceId) {
    Future<String> thisDeviceId() async => deviceId;

    final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: thisDeviceId);
    final roleCandidatesService = OcptRoleCandidatesService(
      logger: const SilentLogger(),
      deviceId: thisDeviceId,
    );
    final elementsService = OcptElementsService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      deviceId: thisDeviceId,
      joinedProjects: _noneJoined,
    );
    final locationsService = OcptLocationsService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      floorPlanService: OcptFloorPlanService(
        logger: const SilentLogger(),
        assetsService: assetsService,
        deviceId: thisDeviceId,
        joinedProjects: _noneJoined,
      ),
      deviceId: thisDeviceId,
      joinedProjects: _noneJoined,
    );
    final roleIndexService = OcptRoleIndexService(
      logger: const SilentLogger(),
      elementsService: elementsService,
      roleCandidatesService: roleCandidatesService,
      deviceId: thisDeviceId,
    );
    final breakdownService = OcptBreakdownService(
      logger: const SilentLogger(),
      elementsService: elementsService,
      locationsService: locationsService,
      deviceId: thisDeviceId,
    );
    final shotListService = OcptShotListService(
      logger: const SilentLogger(),
      roleIndexService: roleIndexService,
      storyboardService: OcptStoryboardService(
        logger: const SilentLogger(),
        assetsService: assetsService,
        deviceId: thisDeviceId,
        joinedProjects: _noneJoined,
      ),
      floorPlanService: OcptFloorPlanService(
        logger: const SilentLogger(),
        assetsService: assetsService,
        deviceId: thisDeviceId,
        joinedProjects: _noneJoined,
      ),
      deviceId: thisDeviceId,
    );
    final screenplayService = OcptScreenplayService(
      logger: const SilentLogger(),
      sceneIndexService: const OcptSceneIndexService(logger: SilentLogger()),
      shotListService: shotListService,
      shotCoverageService: OcptShotCoverageService(
        logger: const SilentLogger(),
        deviceId: thisDeviceId,
      ),
      roleIndexService: roleIndexService,
      breakdownService: breakdownService,
      scheduleService: OcptScheduleService(logger: const SilentLogger(), deviceId: thisDeviceId),
      deviceId: thisDeviceId,
    );

    final changesetService = OcptChangesetService(
      logger: const SilentLogger(),
      mergeService: OcptMergeService(
        logger: const SilentLogger(),
        screenplayMergeService: OcptScreenplayMergeService(
          logger: const SilentLogger(),
          screenplayService: screenplayService,
          deviceId: thisDeviceId,
        ),
      ),
    );

    return (
      screenplayService: screenplayService,
      shotListService: shotListService,
      changesetService: changesetService,
    );
  }

  late Directory tempDir;
  late OcptFolderRemoteStorage storage;
  late OcptProjectDatabase replicaA;
  late OcptProjectDatabase replicaB;
  late ({
    OcptScreenplayService screenplayService,
    OcptShotListService shotListService,
    OcptChangesetService changesetService,
  })
  deviceA;
  late ({
    OcptScreenplayService screenplayService,
    OcptShotListService shotListService,
    OcptChangesetService changesetService,
  })
  deviceB;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_scene_id_convergence_test_');
    final relayDir = Directory('${tempDir.path}/relay')..createSync();
    storage = OcptFolderRemoteStorage(relayDir);
    deviceA = buildDevice('device-a');
    deviceB = buildDevice('device-b');

    // Replica A creates the project and indexes its two scenes, then publishes it.
    replicaA = OcptProjectDatabase.memory();
    await replicaA
        .into(replicaA.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: screenplayId,
            title: 'Title',
            fountainText: const Value(''),
            updatedAt: DateTime.utc(2026),
          ),
        );
    await deviceA.screenplayService
        .saveScreenplayText(
          database: replicaA,
          screenplayId: screenplayId,
          fountainText: originalText,
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
    expect(
      (await deviceA.changesetService.syncOnce(
        database: replicaA,
        storage: storage,
        relayId: relayId,
        deviceId: 'device-a',
      )).status.isSuccess,
      isTrue,
    );

    // Replica B joins with a byte copy of A's file, scene index included.
    final copy = File('${tempDir.path}/replica_b.ocpt');
    await replicaA.customStatement("VACUUM INTO '${copy.path}'");
    replicaB = OcptProjectDatabase.alongsideAnother(copy);

    // Opening a project snapshots its text, as the app does on every open.
    await deviceB.screenplayService
        .snapshotOnProjectOpen(database: replicaB, screenplayId: screenplayId)
        .okOrFail;
  });

  tearDown(() async {
    await replicaA.close();
    await replicaB.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<Map<String, String>> sceneIdsByHeading(OcptProjectDatabase database) async {
    final scenes = await (database.select(
      database.ocptScenesTable,
    )..where((table) => table.isDeleted.not())).get();
    return {for (final scene in scenes) scene.heading: scene.id};
  }

  Future<void> saveOnA(String text) => deviceA.screenplayService
      .saveScreenplayText(
        database: replicaA,
        screenplayId: screenplayId,
        fountainText: text,
        snapshotReason: OcptSnapshotReason.timer,
      )
      .okOrFail;

  Future<void> syncA() async {
    final synced = await deviceA.changesetService.syncOnce(
      database: replicaA,
      storage: storage,
      relayId: relayId,
      deviceId: 'device-a',
    );
    expect(synced.status.isSuccess, isTrue, reason: '${synced.extraInfo}');
    expect(await replicaA.select(replicaA.ocptSyncConflictsTable).get(), isEmpty);
  }

  Future<String> textOf(OcptProjectDatabase database) => deviceA.screenplayService
      .loadScreenplayText(database: database, screenplayId: screenplayId)
      .valueOrFail;

  test('both replicas start from the same scene ids', () async {
    expect(await sceneIdsByHeading(replicaB), await sceneIdsByHeading(replicaA));
  });

  test('a scene written on one replica after the share has the same id on both', () async {
    await saveOnA(extendedText);
    await syncA();

    final pulled = await deviceB.changesetService.syncOnce(
      database: replicaB,
      storage: storage,
      relayId: relayId,
      deviceId: 'device-b',
    );

    expect(pulled.status.isSuccess, isTrue);
    expect(await replicaB.select(replicaB.ocptSyncConflictsTable).get(), isEmpty);
    expect(await textOf(replicaB), extendedText);

    final idsOnA = await sceneIdsByHeading(replicaA);
    final idsOnB = await sceneIdsByHeading(replicaB);
    expect(idsOnB.keys, containsAll(idsOnA.keys));
    expect(idsOnB[newHeading], idsOnA[newHeading]);
  });

  test('a shot added on that new scene reaches the other replica', () async {
    await saveOnA(extendedText);
    await syncA();
    await deviceB.changesetService.syncOnce(
      database: replicaB,
      storage: storage,
      relayId: relayId,
      deviceId: 'device-b',
    );

    final newSceneIdOnA = (await sceneIdsByHeading(replicaA))[newHeading]!;
    final shotId = await deviceA.shotListService
        .createShot(database: replicaA, screenplayId: screenplayId, sceneId: newSceneIdOnA)
        .valueOrFail;
    await syncA();

    final pulled = await deviceB.changesetService.syncOnce(
      database: replicaB,
      storage: storage,
      relayId: relayId,
      deviceId: 'device-b',
    );

    expect(pulled.status.isSuccess, isTrue, reason: '${pulled.extraInfo}');
    final shotOnB = await (replicaB.select(
      replicaB.ocptShotsTable,
    )..where((table) => table.id.equals(shotId))).getSingleOrNull();
    expect(shotOnB, isNotNull);
    expect(
      (await sceneIdsByHeading(replicaB)).values,
      contains(shotOnB!.sceneId),
      reason: 'the shot must hang off a scene replica B knows',
    );
  });

  test('two saves of one line on one replica, then a sync, reach the other cleanly', () async {
    // Typing a new line across two autosaves before the next sync: B never touched the text.
    await saveOnA('$originalText\n\n$newHeading\n\nAction th');
    await saveOnA(extendedText);
    await syncA();

    final pulled = await deviceB.changesetService.syncOnce(
      database: replicaB,
      storage: storage,
      relayId: relayId,
      deviceId: 'device-b',
    );

    expect(pulled.status.isSuccess, isTrue);
    expect(await replicaB.select(replicaB.ocptSyncConflictsTable).get(), isEmpty);
    expect(await textOf(replicaB), extendedText);
  });
}
