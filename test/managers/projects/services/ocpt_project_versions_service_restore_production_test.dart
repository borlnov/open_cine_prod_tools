// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_breakdown_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_service.dart';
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
import 'package:open_cine_prod_tools/models/ocpt_project_version.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of `restoreVersion` and of `hydratePreview` on the production's plan.
void main() {
  // Reading a version's stored summary logs through appLogger(), which requires a global manager
  // instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const codec = OcptProjectVersionCodec(logger: SilentLogger());

  const deviceId = "device-1";

  Future<String> testDeviceId() async => deviceId;

  final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: testDeviceId);

  final roleCandidatesService = OcptRoleCandidatesService(
    logger: const SilentLogger(),
    deviceId: testDeviceId,
  );

  final scheduleService = OcptScheduleService(logger: const SilentLogger(), deviceId: testDeviceId);

  final elementsService = OcptElementsService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );

  final floorPlanService = OcptFloorPlanService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );

  final locationsService = OcptLocationsService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    floorPlanService: floorPlanService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );

  final roleIndexService = OcptRoleIndexService(
    logger: const SilentLogger(),
    elementsService: elementsService,
    roleCandidatesService: roleCandidatesService,
    deviceId: testDeviceId,
  );

  final breakdownService = OcptBreakdownService(
    logger: const SilentLogger(),
    elementsService: elementsService,
    locationsService: locationsService,
    deviceId: testDeviceId,
  );

  // Used directly by the breakdown restore tests below, to seed a real scene index and a real
  // reconciled role — separate from the one `service` builds for its own screenplay-snapshotting
  // needs, but a stateless collaborator over the same database, so the two never disagree.
  final screenplayService = OcptScreenplayService(
    logger: const SilentLogger(),
    sceneIndexService: const OcptSceneIndexService(logger: SilentLogger()),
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
    scheduleService: scheduleService,
    deviceId: testDeviceId,
  );

  final service = OcptProjectVersionsService(
    logger: const SilentLogger(),
    codec: codec,
    screenplayService: screenplayService,
  );

  const screenplayId = "screenplay-1";

  const appVersion = "0.1.0";

  const margins = FountainPageMargins(
    leftInches: 1.5,
    rightInches: 1,
    topInches: 0.75,
    bottomInches: 1.25,
  );

  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();

    await database
        .into(database.ocptProjectInfoTable)
        .insert(
          OcptProjectInfoTableCompanion.insert(
            name: "My Movie",
            createdAt: DateTime.utc(2026, 1, 4),
            appVersionAtCreation: appVersion,
            pageFormat: OcptPageFormat.a4,
            settingsJson: const Value('{"someSetting":true}'),
          ),
        );

    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: screenplayId,
            title: "Draft",
            fountainText: const Value("INT. HOUSE - DAY\n\nCLARA enters."),
            updatedAt: DateTime.utc(2026, 1, 5),
          ),
        );
  });

  tearDown(() async {
    await database.close();
  });

  /// Creates a version named [name], with the fixed provenance every test here uses.
  Future<OcptProjectVersion> createVersion({String name = "v1 — First read"}) => service
      .createVersion(
        database: database,
        name: name,
        note: "",
        appVersion: appVersion,
        deviceId: deviceId,
        pageMargins: margins,
      )
      .valueOrFail;

  /// Inserts one milestone, one task before it and the person taking the task on.
  Future<void> insertPlan() async {
    await database
        .into(database.ocptPeopleTable)
        .insert(OcptPeopleTableCompanion.insert(id: "person-1"));
    await database
        .into(database.ocptMilestonesTable)
        .insert(
          OcptMilestonesTableCompanion.insert(
            id: "milestone-1",
            name: const Value("Casting closed"),
            date: DateTime(2026, 4, 30),
          ),
        );
    await database
        .into(database.ocptTasksTable)
        .insert(
          OcptTasksTableCompanion.insert(
            id: "task-1",
            title: const Value("Book the casting room"),
            startDate: DateTime(2026, 4),
            deadline: DateTime(2026, 4, 12),
            status: const Value(OcptTaskStatus.inProgress),
            milestoneId: const Value("milestone-1"),
          ),
        );
    await database
        .into(database.ocptTaskAssigneesTable)
        .insert(
          OcptTaskAssigneesTableCompanion.insert(
            id: "assignee-1",
            taskId: "task-1",
            personId: "person-1",
          ),
        );
  }

  test("the plan comes back, and a task written since is tombstoned", () async {
    await insertPlan();
    final version = await createVersion();

    await database
        .update(database.ocptMilestonesTable)
        .write(const OcptMilestonesTableCompanion(name: Value("Casting")));
    await database
        .update(database.ocptTasksTable)
        .write(const OcptTasksTableCompanion(status: Value(OcptTaskStatus.done)));
    await database
        .update(database.ocptTaskAssigneesTable)
        .write(const OcptTaskAssigneesTableCompanion(isDeleted: Value(true)));
    await database
        .into(database.ocptTasksTable)
        .insert(
          OcptTasksTableCompanion.insert(
            id: "task-2",
            startDate: DateTime(2026, 5),
            deadline: DateTime(2026, 5, 2),
          ),
        );

    final result = await service.restoreVersion(
      database: database,
      id: version.id,
      safetyVersionName: "Before restoring",
      appVersion: appVersion,
      deviceId: deviceId,
      pageMargins: margins,
    );

    expect(result.status, OcptProjectRestoreStatus.ok);
    final milestone = await database.select(database.ocptMilestonesTable).getSingle();
    expect(milestone.name, "Casting closed");
    final tasks = {
      for (final row in await database.select(database.ocptTasksTable).get()) row.id: row,
    };
    expect(tasks["task-1"]!.status, OcptTaskStatus.inProgress);
    expect(tasks["task-1"]!.milestoneId, "milestone-1");
    expect(tasks["task-2"]!.isDeleted, isTrue);
    final assignee = await database.select(database.ocptTaskAssigneesTable).getSingle();
    expect(assignee.isDeleted, isFalse);
    final stamps = [
      for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
        "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}",
    ];
    expect(
      stamps,
      containsAll([
        "milestones/milestone-1/name",
        "tasks/task-1/status",
        "task_assignees/assignee-1/isDeleted",
      ]),
    );
  });

  test("previewing a version shows its plan", () async {
    await insertPlan();
    final version = await createVersion();
    final payload =
        (await service.loadPayload(database: database, id: version.id).valueOrFail).value!;

    final previewDatabase = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(previewDatabase.close);
    await service
        .hydratePreview(
          workingDatabase: database,
          database: previewDatabase,
          projectInfo: await database.select(database.ocptProjectInfoTable).getSingle(),
          payload: payload,
        )
        .okOrFail;

    expect(
      (await previewDatabase.select(previewDatabase.ocptMilestonesTable).getSingle()).id,
      "milestone-1",
    );
    expect(
      (await previewDatabase.select(previewDatabase.ocptTasksTable).getSingle()).title,
      "Book the casting room",
    );
    expect(
      (await previewDatabase.select(previewDatabase.ocptTaskAssigneesTable).getSingle()).personId,
      "person-1",
    );
  });
}
