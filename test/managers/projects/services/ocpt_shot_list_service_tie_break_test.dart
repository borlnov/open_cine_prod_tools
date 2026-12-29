// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_rows.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_shot_list_service_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of the order two shots with the same `sortKey` are read in.
void main() {
  const assetsService = OcptAssetsService(logger: SilentLogger(), deviceId: testDeviceId);
  const elementsService = OcptElementsService(
    logger: SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );
  const floorPlanService = OcptFloorPlanService(
    logger: SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );
  const shotListService = OcptShotListService(
    logger: SilentLogger(),
    roleIndexService: OcptRoleIndexService(
      logger: SilentLogger(),
      elementsService: elementsService,
      roleCandidatesService: OcptRoleCandidatesService(
        logger: SilentLogger(),
        deviceId: testDeviceId,
      ),
      deviceId: testDeviceId,
    ),
    storyboardService: OcptStoryboardService(
      logger: SilentLogger(),
      assetsService: assetsService,
      deviceId: testDeviceId,
      joinedProjects: _noneJoined,
    ),
    floorPlanService: floorPlanService,
    deviceId: testDeviceId,
  );

  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: "screenplay-1",
            title: "Draft",
            updatedAt: DateTime.now(),
          ),
        );
    await database
        .into(database.ocptScenesTable)
        .insert(
          OcptScenesTableCompanion.insert(
            id: "scene-1",
            screenplayId: "screenplay-1",
            position: 0,
            heading: "INT. HOUSE - DAY",
            charStart: 0,
            charEnd: 10,
          ),
        );
    // Inserted in the reverse of the order their ids sort in, all with the same key: what two
    // devices appending a shot at once leave behind.
    for (final id in const ["shot-c", "shot-a", "shot-b"]) {
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(
              id: id,
              screenplayId: "screenplay-1",
              sceneId: const Value("scene-1"),
              position: 0,
              sortKey: const Value("a0"),
            ),
          );
    }
  });

  tearDown(() async {
    await database.close();
  });

  test("the shot list numbers two shots with the same key by their id", () async {
    final snapshot = await shotListService
        .loadShotList(database: database, screenplayId: "screenplay-1", episodeNumber: null)
        .valueOrFail;

    final sequence = snapshot.sequences.single as OcptSceneShotSequence;
    expect(sequence.shots.map((shot) => shot.id), ["shot-a", "shot-b", "shot-c"]);
    expect(sequence.shots.map((shot) => shot.position), [0, 1, 2]);
  });

  test("the rows of a group come in the same order", () async {
    final rows = await OcptShotListRows.shotRowsOfGroup(
      database: database,
      screenplayId: "screenplay-1",
      sceneId: "scene-1",
    );

    expect(rows.map((row) => row.id), ["shot-a", "shot-b", "shot-c"]);
  });
}
