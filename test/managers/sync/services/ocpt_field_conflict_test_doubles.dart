// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_sync_replica_test_doubles.dart';

/// What a replica of the field conflict tests does to rows of any table, as a user's write would:
/// stamped as its own device's.
extension OcptFieldConflictReplica on OcptSyncReplica {
  /// Find the table named [name] of the replica's file.
  TableInfo<Table, Object?> _table(String name) =>
      database.allTables.firstWhere((table) => table.actualTableName == name);

  /// Insert a row through [insert] into [table] and stamp every column of it.
  Future<void> insertRow<D extends DataClass>(
    TableInfo<Table, D> table,
    String rowId,
    Insertable<D> insert,
  ) => database.transaction(() async {
    await database.into(table).insert(insert);
    final row = await (database.select(
      table,
    )..where((t) => (t as dynamic).id.equals(rowId) as Expression<bool>)).getSingle();
    final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
    stamps.stampExistingRow(table: table, rowId: rowId, row: row);
    await stamps.flush(database);
  });

  /// Insert a shot of the replica's screenplay.
  Future<void> insertShot(String id) => insertRow(
    database.ocptShotsTable,
    id,
    OcptShotsTableCompanion.insert(id: id, screenplayId: ocptSyncReplicaScreenplayId, position: 0),
  );

  /// Insert a person.
  Future<void> insertPerson(String id, {String notes = ''}) => insertRow(
    database.ocptPeopleTable,
    id,
    OcptPeopleTableCompanion.insert(id: id, notes: Value(notes)),
  );

  /// Write [values] (by SQL column name) on the row [rowId] of [tableName], and stamp them.
  Future<void> setColumns(String tableName, String rowId, Map<String, Object?> values) =>
      database.transaction(() async {
        final table = _table(tableName);
        await OcptRawRowOps.write(database: database, table: table, rowId: rowId, values: values);
        final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
        stamps.stampColumns(
          tableName: tableName,
          rowId: rowId,
          columnNames: [for (final name in values.keys) _dart(name)],
        );
        await stamps.flush(database);
      });

  /// Tombstone the row [rowId] of [tableName], as a delete does.
  Future<void> deleteRow(String tableName, String rowId) =>
      setColumns(tableName, rowId, {'is_deleted': 1});

  /// Read the value of [column] (SQL name) of the row [rowId] of [tableName].
  Future<Object?> read(String tableName, String rowId, String column) async =>
      (await OcptRawRowOps.read(
        database: database,
        table: _table(tableName),
        rowId: rowId,
      ))?[column];

  /// Get the conflicts of [kind] about the replica's file, by id.
  Future<List<OcptSyncConflictRow>> conflictsOf(OcptSyncConflictKind kind) async =>
      (await conflicts()).where((row) => row.kind == kind && !row.isDeleted).toList();

  /// Get the conflict rows as comparable text: what each replica must agree on.
  Future<List<String>> conflictSummary() async => [
    for (final row in await conflicts())
      '${row.id}|${row.kind.name}|${row.targetTableName}|${row.rowId}|${row.columnName}|'
          '${row.winnerText}|${row.loserText}|${row.winnerDeviceId}:${row.winnerVersion}|'
          '${row.loserDeviceId}:${row.loserVersion}|${row.isDeleted}',
  ];

  /// Get the decoded value a conflict kept as its loser.
  Object? loserValue(OcptSyncConflictRow row) => ocptDecodeFieldValue(row.loserText);

  /// Get the decoded value a conflict kept as its winner.
  Object? winnerValue(OcptSyncConflictRow row) => ocptDecodeFieldValue(row.winnerText);

  static String _dart(String sql) {
    final words = sql.split('_');

    return words.first + words.skip(1).map((w) => w[0].toUpperCase() + w.substring(1)).join();
  }
}

/// Count the changesets of the folder relay [storage].
Future<int> relayChangesetCount(OcptFolderRemoteStorage storage) async =>
    (await storage.readSince(OcptSequenceNumber.zero)).value!.length;

/// Create a temporary folder for a relay.
Future<Directory> createRelayDirectory(String prefix) => Directory.systemTemp.createTemp(prefix);

/// Assert that [replicas] hold the same conflicts.
Future<void> expectSameConflicts(List<OcptSyncReplica> replicas) async {
  final first = await replicas.first.conflictSummary();
  for (final replica in replicas.skip(1)) {
    expect(await replica.conflictSummary(), first, reason: replica.deviceId);
  }
}
