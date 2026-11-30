// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

/// Run the tests of the base-aware saves of [OcptRowStampService].
void main() {
  late OcptProjectDatabase database;

  setUp(() => database = OcptProjectDatabase.memory());

  tearDown(() => database.close());

  /// Insert a shot holding [framing] and [shotSize], each stamped by [writer].
  Future<OcptShotRow> insertShot({
    String framing = 'base',
    String shotSize = 'MS',
    String writer = 'peer',
  }) async {
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(id: 'sp', title: 'T', updatedAt: DateTime(2026)),
        );
    await database
        .into(database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(
            id: 'shot-1',
            screenplayId: 'sp',
            position: 0,
            framing: Value(framing),
            shotSize: Value(shotSize),
          ),
        );
    await database.batch(
      (batch) => batch.insertAll(database.ocptRowFieldVersionsTable, [
        for (final column in ['framing', 'shotSize'])
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'shots',
            rowId: 'shot-1',
            columnName: column,
            version: 5,
            deviceId: writer,
          ),
      ]),
    );

    return (database.select(database.ocptShotsTable)).getSingle();
  }

  /// Save [next] over [current] as device `me`, with [bases] when given.
  Future<void> save(OcptShotRow current, OcptShotRow next, {Map<String, Object?>? bases}) =>
      database.transaction(() async {
        final stamps = await OcptRowStampService.seed(database: database, deviceId: 'me');
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptShotsTable,
          rowId: 'shot-1',
          current: current,
          next: next,
          stamps: stamps,
          bases: bases,
        );
        await stamps.flush(database);
      });

  Future<List<OcptSyncConflictRow>> conflicts(OcptSyncConflictKind kind) async =>
      (await database.select(database.ocptSyncConflictsTable).get())
          .where((row) => row.kind == kind)
          .toList();

  test('a long text replacing a peer text it did not start from opens a conflict', () async {
    final current = await insertShot(framing: 'peer text');
    await save(current, current.copyWith(framing: 'typed'), bases: {'framing': 'base'});

    final found = await conflicts(OcptSyncConflictKind.fieldOverwritten);
    expect(found, hasLength(1));
    expect(found.single.loserText, contains('peer text'));
    expect(found.single.winnerText, contains('typed'));
    expect(found.single.loserDeviceId, 'peer');
  });

  test('a short value replacing a peer value is told in the journal', () async {
    final current = await insertShot(shotSize: 'CU');
    await save(current, current.copyWith(shotSize: 'WS'), bases: {'shotSize': 'MS'});

    expect(await conflicts(OcptSyncConflictKind.fieldJournal), hasLength(1));
    expect(await conflicts(OcptSyncConflictKind.fieldOverwritten), isEmpty);
  });

  test('an enumeration replacing a peer one is recorded as the name it is stored as', () async {
    final current = await insertShot();
    await database.customStatement("UPDATE shots SET status = 'retake' WHERE id = 'shot-1'");
    await database.customStatement(
      "INSERT OR REPLACE INTO row_field_versions (table_name, row_id, column_name, version, "
      "device_id) VALUES ('shots', 'shot-1', 'status', 9, 'peer')",
    );
    final stored = await (database.select(database.ocptShotsTable)).getSingle();
    await save(
      stored,
      stored.copyWith(status: OcptShotStatus.shot),
      bases: {'status': current.status},
    );

    final found = await conflicts(OcptSyncConflictKind.fieldJournal);
    expect(found, hasLength(1));
    expect(found.single.loserText, '"retake"');
    expect(found.single.winnerText, '"shot"');
  });

  test('nothing is recorded when the stored value is the base or the new value', () async {
    final current = await insertShot();
    await save(current, current.copyWith(framing: 'typed'), bases: {'framing': 'base'});
    final again = await (database.select(database.ocptShotsTable)).getSingle();
    await save(again, again.copyWith(framing: 'typed again'), bases: {'framing': 'typed again'});

    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });

  test('a lone device never meets a conflict with itself', () async {
    final current = await insertShot(framing: 'other window', writer: 'me');
    await save(current, current.copyWith(framing: 'typed'), bases: {'framing': 'base'});

    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });

  test('a project with no stamp at all records nothing', () async {
    final current = await insertShot(framing: 'x');
    await database.delete(database.ocptRowFieldVersionsTable).go();
    await save(current, current.copyWith(framing: 'typed'), bases: {'framing': 'base'});

    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });

  test('the bases of the zone apply to the row they name', () async {
    final current = await insertShot(framing: 'peer text');
    await ocptRunWithEditBases({
      ('shots', 'shot-1'): {'framing': 'base'},
    }, () => save(current, current.copyWith(framing: 'typed')));

    expect(await conflicts(OcptSyncConflictKind.fieldOverwritten), hasLength(1));
  });

  test('a column not named in the bases is written without any check', () async {
    final current = await insertShot(framing: 'peer text');
    await save(current, current.copyWith(framing: 'typed'), bases: {'shotSize': 'MS'});

    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });

  test('a column left at its base keeps what a peer wrote and is not stamped', () async {
    final current = await insertShot(framing: 'peer text');
    await save(
      current,
      current.copyWith(framing: 'base', shotSize: 'WS'),
      bases: {'framing': 'base', 'shotSize': 'MS'},
    );

    final stored = await database.select(database.ocptShotsTable).getSingle();
    expect(stored.framing, 'peer text');
    expect(stored.shotSize, 'WS');
    final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
    expect(
      stamps.where((stamp) => stamp.columnName == 'framing').single.deviceId,
      'peer',
      reason: 'the peer keeps the stamp of the column nobody changed here',
    );
    expect(stamps.where((stamp) => stamp.columnName == 'shotSize').single.deviceId, 'me');
    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });

  test('a save that changes nothing but columns left at their base writes nothing', () async {
    final current = await insertShot(framing: 'peer text');
    await save(current, current.copyWith(framing: 'base'), bases: {'framing': 'base'});

    expect((await database.select(database.ocptShotsTable).getSingle()).framing, 'peer text');
    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });

  test('a column this device wrote itself is never kept at a stale base', () async {
    // The debounce fired and the reload did not finish: the base is older than this device's own
    // last write, and the new value is that stale base again (typed back, Ctrl+Z).
    final current = await insertShot(framing: 'own write', writer: 'me');
    await save(current, current.copyWith(framing: 'base'), bases: {'framing': 'base'});

    expect((await database.select(database.ocptShotsTable).getSingle()).framing, 'base');
    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });

  test('a column nobody stamped is written whatever its base', () async {
    final current = await insertShot(framing: 'stored');
    await database.delete(database.ocptRowFieldVersionsTable).go();
    await save(current, current.copyWith(framing: 'base'), bases: {'framing': 'base'});

    expect((await database.select(database.ocptShotsTable).getSingle()).framing, 'base');
  });

  test('a row only an erased person owns is not told', () async {
    await database
        .into(database.ocptPeopleTable)
        .insert(OcptPeopleTableCompanion.insert(id: 'gone'));
    await database
        .into(database.ocptPersonPositionsTable)
        .insert(
          OcptPersonPositionsTableCompanion.insert(
            id: 'pos-1',
            personId: 'gone',
            customLabel: const Value('peer label'),
          ),
        );
    await database
        .into(database.ocptRowFieldVersionsTable)
        .insert(
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'person_positions',
            rowId: 'pos-1',
            columnName: 'customLabel',
            version: 5,
            deviceId: 'peer',
          ),
        );
    await database.customStatement(
      "INSERT INTO person_erasures (person_id, erased_at, is_deleted) VALUES ('gone', 0, 0)",
    );
    final current = await database.select(database.ocptPersonPositionsTable).getSingle();
    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: 'me');
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptPersonPositionsTable,
        rowId: 'pos-1',
        current: current,
        next: current.copyWith(customLabel: 'typed'),
        stamps: stamps,
        bases: {'customLabel': 'base'},
      );
      await stamps.flush(database);
    });

    expect(await database.select(database.ocptSyncConflictsTable).get(), isEmpty);
  });
}
