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
import 'package:open_cine_prod_tools/models/ocpt_project_version.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of `restoreVersion` and of `hydratePreview` on the recording devices, their reels
/// and the lines of the takes.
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
  );

  final floorPlanService = OcptFloorPlanService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
  );

  final locationsService = OcptLocationsService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    floorPlanService: floorPlanService,
    deviceId: testDeviceId,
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
      ),
      floorPlanService: OcptFloorPlanService(
        logger: const SilentLogger(),
        assetsService: assetsService,
        deviceId: testDeviceId,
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

  group("recording devices", () {
    /// Seeds a take of a shot with a camera, its reel and a verified line on that take.
    Future<void> seedCameraOnATake() async {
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
              recordedAt: DateTime.utc(2026, 3, 10, 9),
            ),
          );
      await database
          .into(database.ocptRecordingDevicesTable)
          .insert(
            OcptRecordingDevicesTableCompanion.insert(
              id: "device-a",
              kind: OcptRecordingDeviceKind.camera,
              label: const Value("A"),
            ),
          );
      await database
          .into(database.ocptRecordingDevicesTable)
          .insert(
            OcptRecordingDevicesTableCompanion.insert(
              id: "device-s",
              kind: OcptRecordingDeviceKind.soundRecorder,
              label: const Value("Son"),
            ),
          );
      await database
          .into(database.ocptRecordingInputsTable)
          .insert(
            OcptRecordingInputsTableCompanion.insert(
              id: "input-1",
              deviceId: "device-s",
              label: const Value("Boom"),
              kind: const Value(OcptMicKind.boom),
            ),
          );
      await database
          .into(database.ocptMediaLoadsTable)
          .insert(
            OcptMediaLoadsTableCompanion.insert(
              id: "load-1",
              deviceId: "device-a",
              label: const Value("A001"),
              shootingDayId: const Value("day-1"),
              mountedAt: DateTime.utc(2026, 3, 10, 7),
            ),
          );
      await database
          .into(database.ocptTakeMediaTable)
          .insert(
            OcptTakeMediaTableCompanion.insert(
              id: "media-1",
              takeId: "take-1",
              deviceId: "device-a",
              loadId: const Value("load-1"),
              fileNumber: const Value("C001"),
              isVerified: const Value(true),
              verdict: const Value(OcptTakeVerdict.good),
            ),
          );
    }

    test(
      "the cameras, the reels and the numbers come back, and what came since is buried",
      () async {
        await seedCameraOnATake();
        final version = await createVersion();

        // Diverge: the number is corrected and un-verified, the camera renamed, a reel opened and a
        // second camera declared with a line of its own.
        await (database.update(
          database.ocptTakeMediaTable,
        )..where((table) => table.id.equals("media-1"))).write(
          const OcptTakeMediaTableCompanion(
            fileNumber: Value("C009"),
            isVerified: Value(false),
            verdict: Value(OcptTakeVerdict.noGood),
          ),
        );
        await (database.update(database.ocptRecordingDevicesTable)
              ..where((table) => table.id.equals("device-a")))
            .write(const OcptRecordingDevicesTableCompanion(label: Value("Z")));
        await database
            .into(database.ocptRecordingDevicesTable)
            .insert(
              OcptRecordingDevicesTableCompanion.insert(
                id: "device-b",
                kind: OcptRecordingDeviceKind.camera,
                label: const Value("B"),
              ),
            );
        await (database.update(
          database.ocptRecordingInputsTable,
        )..where((table) => table.id.equals("input-1"))).write(
          const OcptRecordingInputsTableCompanion(
            label: Value("Plant"),
            kind: Value(OcptMicKind.plant),
          ),
        );
        await database
            .into(database.ocptRecordingInputsTable)
            .insert(
              OcptRecordingInputsTableCompanion.insert(
                id: "input-2",
                deviceId: "device-s",
                label: const Value("HF"),
                kind: const Value(OcptMicKind.lavalier),
              ),
            );
        await database
            .into(database.ocptMediaLoadsTable)
            .insert(
              OcptMediaLoadsTableCompanion.insert(
                id: "load-2",
                deviceId: "device-b",
                label: const Value("B001"),
                mountedAt: DateTime.utc(2026, 3, 10, 10),
              ),
            );
        await database
            .into(database.ocptTakeMediaTable)
            .insert(
              OcptTakeMediaTableCompanion.insert(
                id: "media-2",
                takeId: "take-1",
                deviceId: "device-b",
                loadId: const Value("load-2"),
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
        final line = await (database.select(
          database.ocptTakeMediaTable,
        )..where((table) => table.id.equals("media-1"))).getSingle();
        expect(line.fileNumber, "C001");
        expect(line.isVerified, isTrue);
        expect(line.verdict, OcptTakeVerdict.good);
        final camera = await (database.select(
          database.ocptRecordingDevicesTable,
        )..where((table) => table.id.equals("device-a"))).getSingle();
        expect(camera.label, "A");
        final boom = await (database.select(
          database.ocptRecordingInputsTable,
        )..where((table) => table.id.equals("input-1"))).getSingle();
        expect(boom.label, "Boom");
        expect(boom.kind, OcptMicKind.boom);
        final radio = await (database.select(
          database.ocptRecordingInputsTable,
        )..where((table) => table.id.equals("input-2"))).getSingle();
        expect(radio.isDeleted, isTrue);
        // What the version never held is tombstoned, not deleted, like every other row.
        for (final (table, id) in [
          ("device", "device-b"),
          ("load", "load-2"),
          ("line", "media-2"),
        ]) {
          final tombstoned = switch (table) {
            "device" => (await (database.select(
              database.ocptRecordingDevicesTable,
            )..where((row) => row.id.equals(id))).getSingle()).isDeleted,
            "load" => (await (database.select(
              database.ocptMediaLoadsTable,
            )..where((row) => row.id.equals(id))).getSingle()).isDeleted,
            _ => (await (database.select(
              database.ocptTakeMediaTable,
            )..where((row) => row.id.equals(id))).getSingle()).isDeleted,
          };
          expect(tombstoned, isTrue, reason: table);
        }
        final stamps = {
          for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
            "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}",
        };
        expect(stamps, contains("take_media/media-1/fileNumber"));
      },
    );

    test("previewing a version shows its devices, reels and lines, tombstones included", () async {
      await seedCameraOnATake();
      await (database.update(database.ocptTakeMediaTable)
            ..where((table) => table.id.equals("media-1")))
          .write(const OcptTakeMediaTableCompanion(isDeleted: Value(true)));
      final version = await createVersion();
      final payload =
          (await service.loadPayload(database: database, id: version.id).valueOrFail).value!;

      final previewDatabase = OcptProjectDatabase.memory(isPreview: true);
      addTearDown(previewDatabase.close);
      await service
          .hydratePreview(
            database: previewDatabase,
            projectInfo: await database.select(database.ocptProjectInfoTable).getSingle(),
            payload: payload,
          )
          .okOrFail;

      final devices = await previewDatabase.select(previewDatabase.ocptRecordingDevicesTable).get();
      final device = devices.firstWhere((row) => row.id == "device-a");
      expect(device.kind, OcptRecordingDeviceKind.camera);
      final input = await previewDatabase
          .select(previewDatabase.ocptRecordingInputsTable)
          .getSingle();
      expect(input.id, "input-1");
      expect(input.deviceId, "device-s");
      expect(input.kind, OcptMicKind.boom);
      final load = await previewDatabase.select(previewDatabase.ocptMediaLoadsTable).getSingle();
      expect(load.label, "A001");
      final line = await previewDatabase.select(previewDatabase.ocptTakeMediaTable).getSingle();
      expect(line.fileNumber, "C001");
      expect(line.isVerified, isTrue);
      expect(line.isDeleted, isTrue);
    });

    /// Seeds a tag on the take of [seedCameraOnATake], naming the camera, and a typed one buried.
    Future<void> seedTags() async {
      await seedCameraOnATake();
      await database
          .into(database.ocptTakeTagsTable)
          .insert(
            OcptTakeTagsTableCompanion.insert(
              id: "tag-1",
              takeId: "take-1",
              phraseKey: const Value("blur"),
              family: const Value(OcptTakeTagFamily.image),
              deviceId: const Value("device-a"),
              createdAt: DateTime.utc(2026, 3, 10, 9, 5),
              sortKey: const Value("a0"),
            ),
          );
      await database
          .into(database.ocptTakeTagsTable)
          .insert(
            OcptTakeTagsTableCompanion.insert(
              id: "tag-2",
              takeId: "take-1",
              label: const Value("Dog"),
              createdAt: DateTime.utc(2026, 3, 10, 9, 6),
              sortKey: const Value("a1"),
              isDeleted: const Value(true),
            ),
          );
    }

    test("the notes of a take come back, and what came since is buried", () async {
      await seedTags();
      final version = await createVersion();

      await (database.update(database.ocptTakeTagsTable)
            ..where((table) => table.id.equals("tag-1")))
          .write(const OcptTakeTagsTableCompanion(isDeleted: Value(true)));
      await database
          .into(database.ocptTakeTagsTable)
          .insert(
            OcptTakeTagsTableCompanion.insert(
              id: "tag-3",
              takeId: "take-1",
              label: const Value("Later"),
              createdAt: DateTime.utc(2026, 3, 10, 10),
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

      final rows = {
        for (final row in await database.select(database.ocptTakeTagsTable).get()) row.id: row,
      };
      expect(rows["tag-1"]!.isDeleted, isFalse);
      expect(rows["tag-1"]!.deviceId, "device-a");
      expect(rows["tag-2"]!.isDeleted, isTrue);
      expect(rows["tag-3"]!.isDeleted, isTrue);
    });

    test("previewing a version shows its notes, tombstones included", () async {
      await seedTags();
      final version = await createVersion();
      final payload =
          (await service.loadPayload(database: database, id: version.id).valueOrFail).value!;

      final previewDatabase = OcptProjectDatabase.memory(isPreview: true);
      addTearDown(previewDatabase.close);
      await service
          .hydratePreview(
            database: previewDatabase,
            projectInfo: await database.select(database.ocptProjectInfoTable).getSingle(),
            payload: payload,
          )
          .okOrFail;

      final rows = await previewDatabase.select(previewDatabase.ocptTakeTagsTable).get();
      expect(rows.map((row) => row.id).toSet(), {"tag-1", "tag-2"});
      expect(rows.firstWhere((row) => row.id == "tag-2").isDeleted, isTrue);
    });
  });
}
