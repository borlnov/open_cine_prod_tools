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
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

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
          .into(database.ocptElementsTable)
          .insert(
            OcptElementsTableCompanion.insert(
              id: "body-1",
              name: "Alexa",
              category: OcptElementCategory.camera,
              sourceKind: OcptElementSourceKind.rented,
              returnDate: Value(DateTime(2026, 3, 12)),
              returnMinute: const Value(1080),
            ),
          );
      await database
          .into(database.ocptTakeMediaTable)
          .insert(
            OcptTakeMediaTableCompanion.insert(
              id: "media-1",
              elementId: const Value("body-1"),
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
            elementId: Value(null),
          ),
        );
        await (database.update(
          database.ocptElementsTable,
        )..where((table) => table.id.equals("body-1"))).write(
          const OcptElementsTableCompanion(returnDate: Value(null), returnMinute: Value(null)),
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
        expect(line.elementId, "body-1");
        final body = await database.select(database.ocptElementsTable).getSingle();
        expect(body.returnDate, DateTime(2026, 3, 12));
        expect(body.returnMinute, 1080);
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
            workingDatabase: database,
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
      expect(line.elementId, "body-1");
      final body = await previewDatabase.select(previewDatabase.ocptElementsTable).getSingle();
      expect(body.returnDate, DateTime(2026, 3, 12));
      expect(body.returnMinute, 1080);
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
            workingDatabase: database,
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
  group("media cards", () {
    /// Seeds a camera, a card that is on its reel, a buried card and the option turned on.
    Future<void> seedCards() async {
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
          .into(database.ocptMediaCardsTable)
          .insert(
            OcptMediaCardsTableCompanion.insert(
              id: "card-1",
              kind: OcptRecordingDeviceKind.camera,
              label: const Value("Carte 1"),
              sortKey: const Value("a0"),
            ),
          );
      await database
          .into(database.ocptMediaCardsTable)
          .insert(
            OcptMediaCardsTableCompanion.insert(
              id: "card-2",
              kind: OcptRecordingDeviceKind.camera,
              label: const Value("Carte 2"),
              sortKey: const Value("a1"),
              isDeleted: const Value(true),
            ),
          );
      await database
          .into(database.ocptOnSetSettingsTable)
          .insert(
            OcptOnSetSettingsTableCompanion.insert(
              id: "settings-1",
              tracksMediaOffload: const Value(true),
            ),
          );
      await database
          .into(database.ocptMediaLoadsTable)
          .insert(
            OcptMediaLoadsTableCompanion.insert(
              id: "load-1",
              deviceId: "device-a",
              label: const Value("A001"),
              cardId: const Value("card-1"),
              mountedAt: DateTime.utc(2026, 3, 10, 7),
              offloadedAt: Value(DateTime.utc(2026, 3, 10, 19)),
              offloadedBy: const Value("DIT"),
              backupCount: const Value(2),
            ),
          );
    }

    test("the cards, the option and the offload of a reel come back", () async {
      await seedCards();
      final version = await createVersion();

      // Diverge: a card renamed, the option turned off, the offload undone, a card declared.
      await (database.update(database.ocptMediaCardsTable)
            ..where((table) => table.id.equals("card-1")))
          .write(const OcptMediaCardsTableCompanion(label: Value("Renamed")));
      await database
          .update(database.ocptOnSetSettingsTable)
          .write(const OcptOnSetSettingsTableCompanion(tracksMediaOffload: Value(false)));
      await database
          .update(database.ocptMediaLoadsTable)
          .write(
            const OcptMediaLoadsTableCompanion(
              offloadedAt: Value(null),
              offloadedBy: Value(""),
              backupCount: Value(0),
            ),
          );
      await database
          .into(database.ocptMediaCardsTable)
          .insert(
            OcptMediaCardsTableCompanion.insert(
              id: "card-3",
              kind: OcptRecordingDeviceKind.camera,
              label: const Value("Carte 3"),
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
      final cards = {
        for (final row in await database.select(database.ocptMediaCardsTable).get()) row.id: row,
      };
      expect(cards["card-1"]!.label, "Carte 1");
      expect(cards["card-2"]!.isDeleted, isTrue);
      // A card the version never held is tombstoned, not deleted.
      expect(cards["card-3"]!.isDeleted, isTrue);
      final settings = await database.select(database.ocptOnSetSettingsTable).getSingle();
      expect(settings.tracksMediaOffload, isTrue);
      final load = await database.select(database.ocptMediaLoadsTable).getSingle();
      expect(load.cardId, "card-1");
      expect(load.offloadedAt, DateTime.utc(2026, 3, 10, 19));
      expect(load.offloadedBy, "DIT");
      expect(load.backupCount, 2);
    });

    test("restoring a version written before the cards existed switches the option off", () async {
      final version = await createVersion();
      await seedCards();
      await database
          .update(database.ocptMediaLoadsTable)
          .write(const OcptMediaLoadsTableCompanion(cardId: Value(null)));

      final result = await service.restoreVersion(
        database: database,
        id: version.id,
        safetyVersionName: "Before restoring",
        appVersion: appVersion,
        deviceId: deviceId,
        pageMargins: margins,
      );

      expect(result.status, OcptProjectRestoreStatus.ok);
      final settings = await database.select(database.ocptOnSetSettingsTable).getSingle();
      expect(settings.isDeleted, isTrue);
      final cards = await database.select(database.ocptMediaCardsTable).get();
      expect(cards.every((row) => row.isDeleted), isTrue);
    });

    test("previewing a version shows its cards and its option, tombstones included", () async {
      await seedCards();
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

      final cards = await previewDatabase.select(previewDatabase.ocptMediaCardsTable).get();
      expect(cards.map((row) => row.id).toSet(), {"card-1", "card-2"});
      expect(cards.firstWhere((row) => row.id == "card-2").isDeleted, isTrue);
      final settings = await previewDatabase.select(previewDatabase.ocptOnSetSettingsTable).get();
      expect(settings.single.tracksMediaOffload, isTrue);
      final load = await previewDatabase.select(previewDatabase.ocptMediaLoadsTable).getSingle();
      expect(load.cardId, "card-1");
      expect(load.backupCount, 2);
    });
  });
}
