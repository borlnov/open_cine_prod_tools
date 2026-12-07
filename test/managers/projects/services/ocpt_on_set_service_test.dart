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
}
