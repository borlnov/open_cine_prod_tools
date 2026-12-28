// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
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
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_conflict_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_screenplay_merge_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// The screenplay every [OcptSyncReplica] of these tests holds.
const ocptSyncReplicaScreenplayId = 'screenplay-1';

/// One replica of a shared project: its own file, and the services of one app instance bound to
/// one device id, every write stamped as that device's own — what the sync scenarios drive.
class OcptSyncReplica {
  /// The device id the replica writes as.
  final String deviceId;

  /// The replica's project file.
  final OcptProjectDatabase database;

  /// The screenplay service of the replica.
  final OcptScreenplayService screenplayService;

  /// The shot list service of the replica.
  final OcptShotListService shotListService;

  /// The changeset engine of the replica.
  final OcptChangesetService changesetService;

  /// The service reading the conflicts of the replica and writing the decisions about them.
  final OcptConflictService conflictService;

  /// Build the replica [deviceId] over [database].
  factory OcptSyncReplica(String deviceId, OcptProjectDatabase database) {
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
    OcptFloorPlanService floorPlanService() => OcptFloorPlanService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      deviceId: thisDeviceId,
      joinedProjects: _noneJoined,
    );
    final locationsService = OcptLocationsService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      floorPlanService: floorPlanService(),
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
      floorPlanService: floorPlanService(),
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

    return OcptSyncReplica._(
      deviceId: deviceId,
      database: database,
      screenplayService: screenplayService,
      shotListService: shotListService,
      conflictService: OcptConflictService(
        logger: const SilentLogger(),
        screenplayService: screenplayService,
        deviceId: thisDeviceId,
      ),
      changesetService: OcptChangesetService(
        logger: const SilentLogger(),
        mergeService: OcptMergeService(
          logger: const SilentLogger(),
          deviceId: thisDeviceId,
          screenplayMergeService: OcptScreenplayMergeService(
            logger: const SilentLogger(),
            screenplayService: screenplayService,
            deviceId: thisDeviceId,
          ),
        ),
      ),
    );
  }

  /// Class constructor
  OcptSyncReplica._({
    required this.deviceId,
    required this.database,
    required this.screenplayService,
    required this.shotListService,
    required this.changesetService,
    required this.conflictService,
  });

  /// Create a replica as a joiner does: a byte copy of this one's file, written to [file].
  Future<OcptSyncReplica> copyTo(String newDeviceId, File file) async {
    // A project is paired by pushing it, which records its text in the history first.
    await seal();
    await database.customStatement("VACUUM INTO '${file.path}'");

    final copy = OcptSyncReplica(newDeviceId, OcptProjectDatabase.alongsideAnother(file));
    // Opening a project snapshots its text, as the app does on every open: the base of a merge.
    await copy.screenplayService
        .snapshotOnProjectOpen(database: copy.database, screenplayId: ocptSyncReplicaScreenplayId)
        .okOrFail;

    return copy;
  }

  /// Save [text] as the screenplay's text, as the editor does.
  Future<void> save(String text) => screenplayService
      .saveScreenplayText(
        database: database,
        screenplayId: ocptSyncReplicaScreenplayId,
        fountainText: text,
        snapshotReason: OcptSnapshotReason.timer,
      )
      .okOrFail;

  /// Record the text in the history, as the first push does: the common ancestor of what the
  /// replicas then write apart.
  Future<void> seal() async {
    await changesetService.mergeService.sealScreenplayTexts(fileDatabase: database).okOrFail;
  }

  /// Push and pull against [storage] as [relayId], and expect it to succeed.
  Future<void> sync(
    OcptRemoteStorage storage, {
    String relayId = 'relay-1',
    Future<void> Function()? beforeApply,
  }) async {
    final synced = await changesetService.syncOnce(
      database: database,
      storage: storage,
      relayId: relayId,
      deviceId: deviceId,
      beforeApply: beforeApply,
    );
    expect(synced.status.isSuccess, isTrue, reason: '$deviceId: ${synced.extraInfo}');
  }

  /// Get the conflicts the merges recorded, oldest first by id.
  Future<List<OcptSyncConflictRow>> conflicts() => (database.select(
    database.ocptSyncConflictsTable,
  )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();

  /// Get the cards the replica shows, grouped from its conflicts.
  Future<List<OcptConflictGroup>> groups() =>
      conflictService.loadGroups(fileDatabase: database).valueOrFail;

  /// Get the screenplay's text.
  Future<String> text() => screenplayService
      .loadScreenplayText(database: database, screenplayId: ocptSyncReplicaScreenplayId)
      .valueOrFail;

  /// Get the live scenes' ids by heading.
  Future<Map<String, String>> liveSceneIds() async {
    final scenes = await (database.select(
      database.ocptScenesTable,
    )..where((table) => table.isDeleted.equals(false))).get();

    return {for (final scene in scenes) scene.heading: scene.id};
  }

  /// Get every live scene row, as `(id, position, heading)`, in position order.
  Future<List<(String, int, String)>> liveScenes() async {
    final scenes =
        await (database.select(database.ocptScenesTable)
              ..where((table) => table.isDeleted.equals(false))
              ..orderBy([(table) => OrderingTerm.asc(table.position)]))
            .get();

    return [for (final scene in scenes) (scene.id, scene.position, scene.heading)];
  }

  /// Create the first replica: an in-memory project holding the empty screenplay.
  static Future<OcptSyncReplica> first(String deviceId) async {
    final database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: ocptSyncReplicaScreenplayId,
            title: 'Title',
            fountainText: const Value(''),
            updatedAt: DateTime.utc(2026),
          ),
        );

    return OcptSyncReplica(deviceId, database);
  }

  /// Close the replica's file.
  Future<void> close() => database.close();
}
