// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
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
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of `restoreVersion` and of `hydratePreview` on the takes.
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

  /// Inserts the shooting day [id], belonging to no episode, tombstoned when [isDeleted].
  Future<void> insertShootingDay({
    required String id,
    DateTime? date,
    String sortKey = "V",
    bool isDeleted = false,
  }) => database
      .into(database.ocptShootingDaysTable)
      .insert(
        OcptShootingDaysTableCompanion.insert(
          id: id,
          date: date ?? DateTime.utc(2026, 3, 10),
          sortKey: Value(sortKey),
          isDeleted: Value(isDeleted),
        ),
      );

  /// Creates a version named [name], with the fixed provenance every test here uses.
  Future<OcptProjectVersion> createVersion({String name = "v1 — First read", String note = ""}) =>
      service
          .createVersion(
            database: database,
            name: name,
            note: note,
            appVersion: appVersion,
            deviceId: deviceId,
            pageMargins: margins,
          )
          .valueOrFail;

  group("takes", () {
    /// Every version stamp the project currently holds, keyed by `<table>/<row>/<column>`.
    Future<Map<String, OcptRowFieldVersionRow>> readStamps() async => {
      for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
        "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}": stamp,
    };

    /// Restores the version [id], with the fixed provenance every test here uses.
    Future<ResultWithStatus<OcptProjectRestoreStatus, OcptPageSetup>> restore(String id) =>
        service.restoreVersion(
          database: database,
          id: id,
          safetyVersionName: "Before restoring",
          appVersion: appVersion,
          deviceId: deviceId,
          pageMargins: margins,
        );

    test("the takes come back, and a take recorded since is tombstoned", () async {
      await insertShootingDay(id: "day-1");
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(id: "shot-1", screenplayId: screenplayId, position: 0),
          );
      Future<void> insertTake(String id, int number, OcptTakeVerdict verdict) => database
          .into(database.ocptTakesTable)
          .insert(
            OcptTakesTableCompanion.insert(
              id: id,
              shotId: const Value("shot-1"),
              takeNumber: number,
              shootingDayId: "day-1",
              result: Value(verdict),
              isCircled: const Value(true),
              durationMs: const Value(42000),
              recordedAt: DateTime.utc(2026, 3, 10, 9),
              sortKey: Value("a$number"),
            ),
          );
      await insertTake("take-1", 1, OcptTakeVerdict.good);

      final version = await createVersion();

      // Diverge: the captured take is judged again and uncircled, and a second one is recorded.
      await (database.update(
        database.ocptTakesTable,
      )..where((table) => table.id.equals("take-1"))).write(
        const OcptTakesTableCompanion(
          result: Value(OcptTakeVerdict.noGood),
          isCircled: Value(false),
        ),
      );
      await insertTake("take-2", 2, OcptTakeVerdict.undecided);

      final result = await restore(version.id);

      expect(result.status, OcptProjectRestoreStatus.ok);
      final restored = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals("take-1"))).getSingle();
      expect(restored.result, OcptTakeVerdict.good);
      expect(restored.isCircled, isTrue);
      expect(restored.durationMs, 42000);
      expect(restored.isDeleted, isFalse);
      // The take the version never held is tombstoned, not deleted, like every other row.
      final later = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals("take-2"))).getSingle();
      expect(later.isDeleted, isTrue);
      final stamps = await readStamps();
      expect(stamps.keys, contains("takes/take-1/result"));
    });

    test("previewing a version shows its takes, tombstones included", () async {
      await insertShootingDay(id: "day-1");
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(id: "shot-1", screenplayId: screenplayId, position: 0),
          );
      await database
          .into(database.ocptTakesTable)
          .insert(
            OcptTakesTableCompanion.insert(
              id: "take-1",
              shotId: const Value("shot-1"),
              takeNumber: 1,
              shootingDayId: "day-1",
              result: const Value(OcptTakeVerdict.noGood),
              recordedAt: DateTime.utc(2026, 3, 10, 9),
              isDeleted: const Value(true),
            ),
          );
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

      final take = await previewDatabase.select(previewDatabase.ocptTakesTable).getSingle();
      expect(take.id, "take-1");
      expect(take.result, OcptTakeVerdict.noGood);
      expect(take.isDeleted, isTrue);
    });

    test("the continuity notes come back, and a note written since is tombstoned", () async {
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(id: "shot-1", screenplayId: screenplayId, position: 0),
          );
      Future<void> insertNote(String id, String body) => database
          .into(database.ocptOnSetNotesTable)
          .insert(
            OcptOnSetNotesTableCompanion.insert(
              id: id,
              shotId: const Value("shot-1"),
              topic: const Value(OcptOnSetTopic.costume),
              body: Value(body),
              createdAt: DateTime.utc(2026, 3, 10, 9),
              sortKey: Value("a$id"),
            ),
          );
      await insertNote("note-1", "Red scarf");

      final version = await createVersion();

      await (database.update(database.ocptOnSetNotesTable)
            ..where((table) => table.id.equals("note-1")))
          .write(const OcptOnSetNotesTableCompanion(body: Value("Blue scarf")));
      await insertNote("note-2", "Hat");

      final result = await restore(version.id);

      expect(result.status, OcptProjectRestoreStatus.ok);
      final restored = await (database.select(
        database.ocptOnSetNotesTable,
      )..where((table) => table.id.equals("note-1"))).getSingle();
      expect(restored.body, "Red scarf");
      expect(restored.topic, OcptOnSetTopic.costume);
      expect(restored.isDeleted, isFalse);
      final later = await (database.select(
        database.ocptOnSetNotesTable,
      )..where((table) => table.id.equals("note-2"))).getSingle();
      expect(later.isDeleted, isTrue);
      expect(await readStamps(), contains("on_set_notes/note-1/body"));
    });

    test("previewing a version shows its continuity notes, tombstones included", () async {
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(id: "shot-1", screenplayId: screenplayId, position: 0),
          );
      await database
          .into(database.ocptOnSetNotesTable)
          .insert(
            OcptOnSetNotesTableCompanion.insert(
              id: "note-1",
              shotId: const Value("shot-1"),
              body: const Value("Red scarf"),
              createdAt: DateTime.utc(2026, 3, 10, 9),
              isDeleted: const Value(true),
            ),
          );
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

      final note = await previewDatabase.select(previewDatabase.ocptOnSetNotesTable).getSingle();
      expect(note.id, "note-1");
      expect(note.body, "Red scarf");
      expect(note.isDeleted, isTrue);
    });
  });
}
