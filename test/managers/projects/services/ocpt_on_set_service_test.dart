// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the on-set service.
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  var deviceName = "device-a";
  Future<String> deviceId() async => deviceName;

  final service = OcptOnSetService(logger: const SilentLogger(), deviceId: deviceId);
  final scheduleService = OcptScheduleService(logger: const SilentLogger(), deviceId: deviceId);

  late OcptProjectDatabase database;

  setUp(() {
    deviceName = "device-a";
    database = OcptProjectDatabase.memory();
  });

  tearDown(() async {
    await database.close();
  });

  /// Insert the screenplay and a shot called [id] hanging off it.
  Future<void> insertShot(String id) async {
    await database
        .into(database.ocptScreenplaysTable)
        .insertOnConflictUpdate(
          OcptScreenplaysTableCompanion.insert(
            id: "screenplay-1",
            title: "Draft",
            updatedAt: DateTime.now(),
          ),
        );
    await database
        .into(database.ocptShotsTable)
        .insert(OcptShotsTableCompanion.insert(id: id, screenplayId: "screenplay-1", position: 0));
  }

  Future<String> createDay() =>
      scheduleService.createDay(database: database, date: DateTime(2026, 8, 10)).valueOrFail;

  test("a project with no designation reads an empty map", () async {
    expect(await service.loadActiveShots(database: database).valueOrFail, isEmpty);
  });

  test("a designation is keyed by its day and the last one wins", () async {
    await insertShot("shot-1");
    await insertShot("shot-2");
    final dayId = await createDay();

    await service.setActiveShot(database: database, dayId: dayId, shotId: "shot-1").okOrFail;
    deviceName = "device-b";
    await service.setActiveShot(database: database, dayId: dayId, shotId: "shot-2").okOrFail;

    final active = await service.loadActiveShots(database: database).valueOrFail;
    expect(active.keys, [dayId]);
    expect(active[dayId]!.shotId, "shot-2");
    expect(active[dayId]!.setByDeviceId, "device-b");
    // One row per day: the second designation rewrote the first.
    expect(await database.select(database.ocptActiveShotsTable).get(), hasLength(1));
  });

  test("a designation is stamped field by field for the sync", () async {
    await insertShot("shot-1");
    final dayId = await createDay();

    await service.setActiveShot(database: database, dayId: dayId, shotId: "shot-1").okOrFail;

    final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
    expect(
      stamps.map((stamp) => "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}"),
      contains("active_shots/$dayId/shotId"),
    );
  });

  test("a null shot clears the designation without removing the row", () async {
    await insertShot("shot-1");
    final dayId = await createDay();
    await service.setActiveShot(database: database, dayId: dayId, shotId: "shot-1").okOrFail;

    await service.setActiveShot(database: database, dayId: dayId, shotId: null).okOrFail;

    final active = await service.loadActiveShots(database: database).valueOrFail;
    expect(active[dayId]!.shotId, isNull);
  });

  test("a tombstoned row is not read back", () async {
    await insertShot("shot-1");
    final dayId = await createDay();
    await service.setActiveShot(database: database, dayId: dayId, shotId: "shot-1").okOrFail;
    await (database.update(database.ocptActiveShotsTable)..where((row) => row.id.equals(dayId)))
        .write(const OcptActiveShotsTableCompanion(isDeleted: Value(true)));

    expect(await service.loadActiveShots(database: database).valueOrFail, isEmpty);
  });

  test("a write is refused on a read-only preview", () async {
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    await service.setActiveShot(database: preview, dayId: "day-1", shotId: "shot-1").okOrFail;

    expect(await service.loadActiveShots(database: preview).valueOrFail, isEmpty);
  });

  group("takes", () {
    Future<String> createTake(String dayId, {String shotId = "shot-1", int? skipTo}) => service
        .createTake(database: database, shotId: shotId, shootingDayId: dayId, skipTo: skipTo)
        .valueOrFail;

    Future<List<int>> liveNumbers() async {
      final takes = await service.loadTakes(database: database).valueOrFail;
      return [for (final take in takes) take.takeNumber];
    }

    test("the first take of a shot is number 1 and the next ones follow", () async {
      await insertShot("shot-1");
      final dayId = await createDay();

      final first = await createTake(dayId);
      await createTake(dayId);
      await createTake(dayId);

      expect(await liveNumbers(), [1, 2, 3]);
      expect(first, ocptTakeId(shotId: "shot-1", takeNumber: 1));
      final takes = await service.loadTakes(database: database).valueOrFail;
      expect(takes.first.verdict, OcptTakeVerdict.undecided);
      expect(takes.first.isCircled, isFalse);
      expect(takes.first.durationMs, isNull);
    });

    test("a take inherits the MOS state of its shot", () async {
      await insertShot("shot-1");
      await (database.update(database.ocptShotsTable)..where((row) => row.id.equals("shot-1")))
          .write(const OcptShotsTableCompanion(isMos: Value(true)));
      final dayId = await createDay();

      await createTake(dayId);

      final takes = await service.loadTakes(database: database).valueOrFail;
      expect(takes.single.isMos, isTrue);
    });

    test("a later take follows the sound of the shot's last take", () async {
      await insertShot("shot-1");
      await (database.update(database.ocptShotsTable)..where((row) => row.id.equals("shot-1")))
          .write(const OcptShotsTableCompanion(isMos: Value(true)));
      final dayId = await createDay();
      final first = await createTake(dayId);
      await (database.update(database.ocptTakesTable)..where((row) => row.id.equals(first))).write(
        const OcptTakesTableCompanion(isMos: Value(false)),
      );

      await createTake(dayId);

      final takes = await service.loadTakes(database: database).valueOrFail;
      expect([for (final take in takes) take.isMos], [false, false]);
    });

    test("deleting the last take gives its number back, as a fresh row", () async {
      await insertShot("shot-1");
      final dayId = await createDay();
      await createTake(dayId);
      final second = await createTake(dayId);
      await service
          .setTakeVerdict(database: database, takeId: second, verdict: OcptTakeVerdict.good)
          .okOrFail;
      await service.setTakeCircled(database: database, takeId: second, isCircled: true).okOrFail;
      await service.setTakeDuration(database: database, takeId: second, durationMs: 4200).okOrFail;

      await service.deleteTake(database: database, takeId: second).okOrFail;
      expect(await liveNumbers(), [1]);

      final again = await createTake(dayId);

      expect(again, second);
      expect(await liveNumbers(), [1, 2]);
      final rewritten = (await service.loadTakes(database: database).valueOrFail).last;
      expect(rewritten.verdict, OcptTakeVerdict.undecided);
      expect(rewritten.isCircled, isFalse);
      expect(rewritten.durationMs, isNull);
      expect(await database.select(database.ocptTakesTable).get(), hasLength(2));
    });

    test("deleting a take in the middle leaves a hole that is not filled", () async {
      await insertShot("shot-1");
      final dayId = await createDay();
      final first = await createTake(dayId);
      await createTake(dayId);

      await service.deleteTake(database: database, takeId: first).okOrFail;
      await createTake(dayId);

      expect(await liveNumbers(), [2, 3]);
    });

    test("skipping to a number only goes upward", () async {
      await insertShot("shot-1");
      final dayId = await createDay();
      await createTake(dayId);

      await createTake(dayId, skipTo: 12);
      await createTake(dayId, skipTo: 5);

      expect(await liveNumbers(), [1, 12, 13]);
    });

    test("the takes of two shots are numbered apart", () async {
      await insertShot("shot-1");
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(id: "shot-2", screenplayId: "screenplay-1", position: 1),
          );
      final dayId = await createDay();

      await createTake(dayId);
      await createTake(dayId);
      await createTake(dayId, shotId: "shot-2");

      final takes = await service.loadTakes(database: database).valueOrFail;
      expect(
        [for (final take in takes) "${take.shotId}/${take.takeNumber}"],
        ["shot-1/1", "shot-1/2", "shot-2/1"],
      );
    });

    test("a take of a deleted shot is not created", () async {
      await insertShot("shot-1");
      final dayId = await createDay();

      final id = await service
          .createTake(database: database, shotId: "missing", shootingDayId: dayId)
          .maybeValueOrFail;

      expect(id, isNull);
      expect(await database.select(database.ocptTakesTable).get(), isEmpty);
    });

    test("a write on a take is stamped field by field for the sync", () async {
      await insertShot("shot-1");
      final dayId = await createDay();
      final id = await createTake(dayId);

      await service
          .setTakeVerdict(database: database, takeId: id, verdict: OcptTakeVerdict.noGood)
          .okOrFail;

      final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
      expect(
        stamps.map((stamp) => "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}"),
        containsAll(["takes/$id/result", "takes/$id/takeNumber"]),
      );
    });

    test("a deleted take is tombstoned, never removed, and cannot be changed", () async {
      await insertShot("shot-1");
      final dayId = await createDay();
      final id = await createTake(dayId);

      await service.deleteTake(database: database, takeId: id).okOrFail;
      await service.setTakeCircled(database: database, takeId: id, isCircled: true).okOrFail;

      final rows = await database.select(database.ocptTakesTable).get();
      expect(rows.single.isDeleted, isTrue);
      expect(rows.single.isCircled, isFalse);
    });

    test("a write is refused on a read-only preview", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      addTearDown(preview.close);

      final id = await service
          .createTake(database: preview, shotId: "shot-1", shootingDayId: "day-1")
          .maybeValueOrFail;

      expect(id, isNull);
      expect(await preview.select(preview.ocptTakesTable).get(), isEmpty);
    });
  });
}
