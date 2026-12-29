// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_coverage_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of a shot added on set.
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  var deviceName = "device-a";
  Future<String> deviceId() async => deviceName;

  final onSetService = OcptOnSetService(logger: const SilentLogger(), deviceId: deviceId);
  final scheduleService = OcptScheduleService(logger: const SilentLogger(), deviceId: deviceId);
  final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: deviceId);
  final elementsService = OcptElementsService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    deviceId: deviceId,
    joinedProjects: _noneJoined,
  );
  final shotListService = OcptShotListService(
    logger: const SilentLogger(),
    roleIndexService: OcptRoleIndexService(
      logger: const SilentLogger(),
      elementsService: elementsService,
      roleCandidatesService: OcptRoleCandidatesService(
        logger: const SilentLogger(),
        deviceId: deviceId,
      ),
      deviceId: deviceId,
    ),
    storyboardService: OcptStoryboardService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      deviceId: deviceId,
      joinedProjects: _noneJoined,
    ),
    floorPlanService: OcptFloorPlanService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      deviceId: deviceId,
      joinedProjects: _noneJoined,
    ),
    deviceId: deviceId,
  );
  final coverageService = OcptShotCoverageService(logger: const SilentLogger(), deviceId: deviceId);

  late OcptProjectDatabase database;
  late String dayId;

  setUp(() async {
    deviceName = "device-a";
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
    for (final (index, id) in const ["scene-1", "scene-2"].indexed) {
      await database
          .into(database.ocptScenesTable)
          .insert(
            OcptScenesTableCompanion.insert(
              id: id,
              screenplayId: "screenplay-1",
              position: index,
              heading: "INT. HALL $index",
              charStart: 0,
              charEnd: 10,
            ),
          );
    }
    dayId = await scheduleService
        .createDay(database: database, date: DateTime(2026, 8, 10))
        .valueOrFail;
  });

  tearDown(() async {
    await database.close();
  });

  Future<String> createShot(String sceneId) => shotListService
      .createShot(database: database, screenplayId: "screenplay-1", sceneId: sceneId)
      .valueOrFail;

  Future<List<OcptShootingSlotRow>> slots() => (database.select(
    database.ocptShootingSlotsTable,
  )..orderBy([(table) => OrderingTerm.asc(table.sortKey)])).get();

  /// The shot ids the day's blocks place, slot by slot in the order of each slot's timetable.
  Future<Map<String, List<String?>>> timetable() async {
    final blocks = await (database.select(
      database.ocptShootingDayBlocksTable,
    )..orderBy([(table) => OrderingTerm.asc(table.sortKey)])).get();

    return {
      for (final slot in await slots())
        slot.id: [
          for (final block in blocks)
            if (block.slotId == slot.id) block.shotId,
        ],
    };
  }

  Future<OcptShotRow> shotRow(String id) =>
      (database.select(database.ocptShotsTable)..where((table) => table.id.equals(id))).getSingle();

  Future<List<String>> characterRoleIds(String shotId) async {
    final rows =
        await (database.select(database.ocptShotCharactersTable)
              ..where((table) => table.shotId.equals(shotId) & table.isDeleted.not())
              ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
            .get();

    return [for (final row in rows) row.roleId];
  }

  test("the shot is marked, appended to its sequence, and nobody is renumbered", () async {
    final first = await createShot("scene-1");
    final second = await createShot("scene-1");
    final keysBefore = {
      for (final id in [first, second]) id: (await shotRow(id)).sortKey,
    };

    final id = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-1", dayId: dayId)
        .valueOrFail;

    final row = await shotRow(id);
    expect(row.needsCheck, isTrue);
    expect(row.checkReason, OcptShotCheckReason.addedOnSet);
    expect(row.sceneId, "scene-1");
    expect(row.status, OcptShotStatus.toShoot);
    expect(row.sortKey.compareTo(keysBefore[second]!), greaterThan(0));
    for (final entry in keysBefore.entries) {
      expect((await shotRow(entry.key)).sortKey, entry.value);
    }
    final snapshot = await shotListService
        .loadShotList(database: database, screenplayId: "screenplay-1", episodeNumber: null)
        .valueOrFail;
    expect(snapshot.shotsById[id]!.position, 2);
    expect(snapshot.shotsById[first]!.position, 0);
  });

  test("taking over the current shot copies the listed fields and nothing else", () async {
    final current = await createShot("scene-1");
    final marc = await shotListService
        .resolveOrCreateRoleId(database: database, screenplayId: "screenplay-1", name: "MARC")
        .valueOrFail;
    final marie = await shotListService
        .resolveOrCreateRoleId(database: database, screenplayId: "screenplay-1", name: "MARIE")
        .valueOrFail;
    await shotListService
        .attachCharacter(database: database, shotId: current, roleId: marie)
        .okOrFail;
    await shotListService
        .attachCharacter(database: database, shotId: current, roleId: marc)
        .okOrFail;
    await shotListService
        .updateShot(
          database: database,
          shotId: current,
          shotSize: const Value("Close-up"),
          abbreviation: const Value("CU"),
          framing: const Value("Over the shoulder"),
          cameraMove: const Value("Dolly in"),
          lens: const Value("50 mm"),
          recordingFormat: const Value("4K · 25 fps"),
          sound: const Value("Boom only"),
          isMos: const Value(true),
          estimatedDurationMs: const Value(90000),
          plannedTakes: const Value(4),
          status: const Value(OcptShotStatus.shot),
          difficultyActing: const Value(4),
          notes: const Value("Keep the ticket in frame"),
          locationNotes: const Value("Noisy hall"),
        )
        .okOrFail;

    final id = await onSetService
        .createShotOnSet(
          database: database,
          sceneId: "scene-1",
          dayId: dayId,
          afterShotId: current,
          takeOverShotId: current,
        )
        .valueOrFail;

    final row = await shotRow(id);
    expect(row.shotSize, "Close-up");
    expect(row.abbreviation, "CU");
    expect(row.lens, "50 mm");
    expect(row.recordingFormat, "4K · 25 fps");
    expect(row.sound, "Boom only");
    expect(row.isMos, isTrue);
    expect(await characterRoleIds(id), [marie, marc]);
    // What is not taken over.
    expect(row.framing, "");
    expect(row.cameraMove, "");
    expect(row.estimatedDurationMs, isNull);
    expect(row.plannedTakes, isNull);
    expect(row.status, OcptShotStatus.toShoot);
    expect(row.difficultyActing, 1);
    expect(row.notes, "");
    expect(row.locationNotes, "");
    expect(row.soundOnlyKind, isNull);
    expect(
      await (database.select(
        database.ocptShotCoveragesTable,
      )..where((table) => table.shotId.equals(id))).get(),
      isEmpty,
    );
    // The current shot is left as it was.
    expect((await shotRow(current)).status, OcptShotStatus.shot);
    expect(await characterRoleIds(current), [marie, marc]);
  });

  test("without taking over, the shot starts empty", () async {
    final current = await createShot("scene-1");
    final marc = await shotListService
        .resolveOrCreateRoleId(database: database, screenplayId: "screenplay-1", name: "MARC")
        .valueOrFail;
    await shotListService
        .attachCharacter(database: database, shotId: current, roleId: marc)
        .okOrFail;
    await shotListService
        .updateShot(database: database, shotId: current, shotSize: const Value("Wide"))
        .okOrFail;

    final id = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-1", dayId: dayId, afterShotId: current)
        .valueOrFail;

    expect((await shotRow(id)).shotSize, "");
    expect(await characterRoleIds(id), isEmpty);
  });

  test("the day entry sits right after the current shot's block, in its slot", () async {
    final first = await createShot("scene-1");
    final current = await createShot("scene-1");
    final last = await createShot("scene-1");
    final morning = (await slots()).single.id;
    final evening = await scheduleService
        .createSlot(database: database, shootingDayId: dayId, anchorMinute: 18 * 60)
        .valueOrFail;
    for (final shotId in [first, current, last]) {
      await scheduleService.placeShot(database: database, slotId: morning, shotId: shotId).okOrFail;
    }
    await scheduleService.placeShot(database: database, slotId: evening, shotId: last).okOrFail;

    final id = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-1", dayId: dayId, afterShotId: current)
        .valueOrFail;

    final plan = await timetable();
    expect(plan[morning], [first, current, id, last]);
    expect(plan[evening], [last]);
  });

  test("a current shot placed in a later slot gets the entry in that slot", () async {
    final first = await createShot("scene-1");
    final current = await createShot("scene-1");
    final morning = (await slots()).single.id;
    final evening = await scheduleService
        .createSlot(database: database, shootingDayId: dayId, anchorMinute: 18 * 60)
        .valueOrFail;
    await scheduleService.placeShot(database: database, slotId: morning, shotId: first).okOrFail;
    await scheduleService.placeShot(database: database, slotId: evening, shotId: current).okOrFail;

    final id = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-1", dayId: dayId, afterShotId: current)
        .valueOrFail;

    final plan = await timetable();
    expect(plan[morning], [first]);
    expect(plan[evening], [current, id]);
  });

  test("without a current shot the entry goes to the end of the main slot", () async {
    final first = await createShot("scene-1");
    final morning = (await slots()).single.id;
    await scheduleService.placeShot(database: database, slotId: morning, shotId: first).okOrFail;
    await scheduleService
        .createSlot(database: database, shootingDayId: dayId, anchorMinute: 18 * 60)
        .okOrFail;

    final id = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-2", dayId: dayId)
        .valueOrFail;

    final plan = await timetable();
    expect(plan[morning], [first, id]);
    expect(plan.values.expand((ids) => ids).where((shotId) => shotId == id), hasLength(1));
  });

  test("everything is written in one transaction", () async {
    await database.customStatement(
      "CREATE TRIGGER refuse_block BEFORE INSERT ON shooting_day_blocks "
      "BEGIN SELECT RAISE(ABORT, 'no block'); END",
    );

    final result = await onSetService.createShotOnSet(
      database: database,
      sceneId: "scene-1",
      dayId: dayId,
    );

    expect(result.isError, isTrue);
    expect(await database.select(database.ocptShotsTable).get(), isEmpty);
    expect(await database.select(database.ocptShotCharactersTable).get(), isEmpty);
    expect(
      await database
          .select(database.ocptRowFieldVersionsTable)
          .get()
          .then((rows) => rows.where((row) => row.targetTableName == "shots")),
      isEmpty,
    );
  });

  test("a sequence that is gone creates nothing", () async {
    final result = await onSetService.createShotOnSet(
      database: database,
      sceneId: "scene-missing",
      dayId: dayId,
    );

    expect(result.isError, isFalse);
    expect(result.value, isNull);
    expect(await database.select(database.ocptShotsTable).get(), isEmpty);
  });

  test("a read-only preview refuses the write", () async {
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    final result = await onSetService.createShotOnSet(
      database: preview,
      sceneId: "scene-1",
      dayId: "day-1",
    );

    expect(result.isError, isFalse);
    expect(result.value, isNull);
    expect(await preview.select(preview.ocptShotsTable).get(), isEmpty);
  });

  test("the author of a shot added on set is read from its stamp", () async {
    final mine = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-1", dayId: dayId)
        .valueOrFail;
    deviceName = "device-b";
    final theirs = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-1", dayId: dayId)
        .valueOrFail;

    final origins = await onSetService.loadAddedOnSetOrigins(database: database).valueOrFail;

    expect(origins.ownDeviceId, "device-b");
    expect(origins.deviceIdByShotId, {mine: "device-a", theirs: "device-b"});
    expect(origins.shotIdsOfOthers, [mine]);
  });

  test("a shot whose flag was cleared has no author to tell", () async {
    final id = await onSetService
        .createShotOnSet(database: database, sceneId: "scene-1", dayId: dayId)
        .valueOrFail;

    await coverageService
        .markAsChecked(database: database, shotId: id, currentFountainText: "")
        .okOrFail;

    final origins = await onSetService.loadAddedOnSetOrigins(database: database).valueOrFail;
    expect(origins.deviceIdByShotId, isEmpty);
    expect((await shotRow(id)).needsCheck, isFalse);
    expect((await shotRow(id)).checkReason, isNull);
  });
}
