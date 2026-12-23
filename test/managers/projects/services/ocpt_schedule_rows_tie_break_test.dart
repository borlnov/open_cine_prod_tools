// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_days_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_rows.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Run the tests of the order two blocks with the same `sortKey` are read in.
void main() {
  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptShootingDaysTable)
        .insert(OcptShootingDaysTableCompanion.insert(id: "day-1", date: DateTime.utc(2026, 5)));
    await database
        .into(database.ocptShootingSlotsTable)
        .insert(OcptShootingSlotsTableCompanion.insert(id: "slot-1", shootingDayId: "day-1"));
    // Inserted in the reverse of the order their ids sort in, all with the same key: what two
    // devices placing a block after the same one at once leave behind.
    for (final id in const ["block-c", "block-a", "block-b"]) {
      await database
          .into(database.ocptShootingDayBlocksTable)
          .insert(
            OcptShootingDayBlocksTableCompanion.insert(
              id: id,
              shootingDayId: "day-1",
              slotId: "slot-1",
              sortKey: const Value("a0"),
            ),
          );
    }
  });

  tearDown(() async {
    await database.close();
  });

  test("the blocks of a slot come in the order of their id", () async {
    final rows = await OcptScheduleRows.liveBlockRowsOfSlot(database: database, slotId: "slot-1");

    expect(rows.map((row) => row.id), ["block-a", "block-b", "block-c"]);
  });

  test("the blocks of a day come in the order of their id", () async {
    final rows = await OcptScheduleRows.liveBlockRowsOfDay(database: database, dayId: "day-1");

    expect(rows.map((row) => row.id), ["block-a", "block-b", "block-c"]);
  });

  test("the schedule lists the blocks of a day in the order of their id", () async {
    final snapshot = await OcptScheduleDaysOps.loadSchedule(database: database);

    expect(snapshot.blocksByDayId["day-1"]!.map((block) => block.id), [
      "block-a",
      "block-b",
      "block-c",
    ]);
  });
}
