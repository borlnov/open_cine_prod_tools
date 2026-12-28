// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// What a replica of the field conflict tests does to rows of any table, as a user's write would:
/// stamped as its own device's.
extension OcptFieldConflictReplica on OcptSyncReplica {
  /// The page margins every version of these tests is cut with.
  static const _margins = FountainPageMargins(
    leftInches: 1.5,
    rightInches: 1,
    topInches: 0.75,
    bottomInches: 1.25,
  );

  /// Get the service of project versions of the replica.
  OcptProjectVersionsService get versionsService => OcptProjectVersionsService(
    logger: const SilentLogger(),
    codec: const OcptProjectVersionCodec(logger: SilentLogger()),
    screenplayService: screenplayService,
  );

  /// Insert a row through [insert] into [table] and stamp every column of it.
  Future<void> insertRow<D extends DataClass>(
    TableInfo<Table, D> table,
    String rowId,
    Insertable<D> insert,
  ) => database.transaction(() async {
    await database.into(table).insert(insert);
    final row = (await database.select(table).get()).firstWhere((r) => r.toJson()['id'] == rowId);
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

  /// Save [value] in [dartColumn] (`framing` or `shotSize`) of shot [shotId] the way a form does,
  /// with [staleBase] as the value the edit started from.
  Future<void> saveWithStaleBase(
    String shotId,
    String dartColumn,
    String value, {
    required String staleBase,
  }) => database.transaction(() async {
    final current = await (database.select(
      database.ocptShotsTable,
    )..where((table) => table.id.equals(shotId))).getSingle();
    final next = dartColumn == 'framing'
        ? current.copyWith(framing: value)
        : current.copyWith(shotSize: value);
    final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptShotsTable,
      rowId: shotId,
      current: current,
      next: next,
      stamps: stamps,
      bases: {dartColumn: staleBase},
    );
    await stamps.flush(database);
  });

  /// Insert a person.
  Future<void> insertPerson(String id) =>
      insertRow(database.ocptPeopleTable, id, OcptPeopleTableCompanion.insert(id: id));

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

  /// Insert a location.
  Future<void> insertLocation(String id) => insertRow(
    database.ocptLocationsTable,
    id,
    OcptLocationsTableCompanion.insert(id: id, name: id),
  );

  /// Insert the project header every project version needs.
  Future<void> insertProjectInfo() => database
      .into(database.ocptProjectInfoTable)
      .insert(
        OcptProjectInfoTableCompanion.insert(
          name: 'Movie',
          createdAt: DateTime.utc(2026),
          appVersionAtCreation: '0.1.0',
          pageFormat: OcptPageFormat.a4,
          settingsJson: const Value('{}'),
        ),
      );

  /// Cut a version named [name] from the replica's project, and answer its id.
  Future<String> createVersion(String name) async =>
      (await versionsService
              .createVersion(
                database: database,
                name: name,
                note: '',
                appVersion: '0.1.0',
                deviceId: deviceId,
                pageMargins: _margins,
              )
              .valueOrFail)
          .id;

  /// Restore the version [id] on the replica.
  Future<OcptProjectRestoreStatus> restoreVersion(String id) async =>
      (await versionsService.restoreVersion(
        database: database,
        id: id,
        safetyVersionName: 'before restoring ${DateTime.now().microsecondsSinceEpoch}',
        appVersion: '0.1.0',
        deviceId: deviceId,
        pageMargins: _margins,
      )).status;

  /// Get the ids of the versions of the replica, the oldest first.
  Future<List<String>> versionIds() async => [
    for (final row in await (database.select(
      database.ocptProjectVersionsTable,
    )..orderBy([(table) => OrderingTerm.asc(table.createdAt)])).get())
      row.id,
  ];

  /// Insert a shooting day.
  Future<void> insertDay(String id) => insertRow(
    database.ocptShootingDaysTable,
    id,
    OcptShootingDaysTableCompanion.insert(id: id, date: DateTime.utc(2026, 5)),
  );

  /// Insert a slot of the shooting day [dayId].
  Future<void> insertSlot(String id, String dayId) => insertRow(
    database.ocptShootingSlotsTable,
    id,
    OcptShootingSlotsTableCompanion.insert(id: id, shootingDayId: dayId),
  );

  /// Tombstone every `(table, row)` of [rows] in one write, as a cascading delete does: they all
  /// carry the same tick.
  Future<void> deleteRowsTogether(List<(String, String)> rows) => database.transaction(() async {
    final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
    for (final (tableName, rowId) in rows) {
      await OcptRawRowOps.write(
        database: database,
        table: _table(tableName),
        rowId: rowId,
        values: {'is_deleted': 1},
      );
      stamps.stampColumns(tableName: tableName, rowId: rowId, columnNames: ['isDeleted']);
    }
    await stamps.flush(database);
  });

  /// Erase the person [personId], as the address book does.
  Future<void> erasePerson(String personId) {
    Future<String> thisDevice() async => deviceId;
    final assets = OcptAssetsService(logger: const SilentLogger(), deviceId: thisDevice);

    return OcptPeopleService(
      logger: const SilentLogger(),
      deviceId: thisDevice,
      assetsService: assets,
      roleCandidatesService: OcptRoleCandidatesService(
        logger: const SilentLogger(),
        deviceId: thisDevice,
      ),
      joinedProjects: _noneJoined,
    ).deletePerson(database: database, personId: personId).okOrFail;
  }

  /// Get the bytes of the live pages of the replica's file, read as text: what anybody opening the
  /// file with another tool would find in it.
  Future<String> rawContent() async {
    final copy = File(
      '${Directory.systemTemp.path}/ocpt_raw_${deviceId}_'
      '${DateTime.now().microsecondsSinceEpoch}.ocpt',
    );
    await database.customStatement("VACUUM INTO '${copy.path}'");
    final text = String.fromCharCodes(await copy.readAsBytes());
    await copy.delete();

    return text;
  }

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

  /// Get the conflicts about columns and rows the replica shows.
  Future<OcptFieldConflicts> fieldConflicts({DateTime? now}) =>
      conflictService.loadFieldConflicts(fileDatabase: database, now: now).valueOrFail;

  /// Decide the conflict [conflictId] as [choice], and expect it to be written.
  Future<OcptConflictResolveOutcome> decide(
    String conflictId,
    OcptConflictChoice choice, {
    Object? editedValue,
    List<String>? expectedStandingIds,
  }) => conflictService
      .resolveField(
        database: database,
        conflictId: conflictId,
        choice: choice,
        editedValue: editedValue,
        expectedStandingIds: expectedStandingIds,
      )
      .valueOrFail;

  /// Get the decoded value a conflict kept as its loser.
  Object? loserValue(OcptSyncConflictRow row) => ocptDecodeFieldValue(row.loserText);

  /// Get the decoded value a conflict kept as its winner.
  Object? winnerValue(OcptSyncConflictRow row) => ocptDecodeFieldValue(row.winnerText);

  /// Find the table named [name] of the replica's file.
  TableInfo<Table, Object?> _table(String name) =>
      database.allTables.firstWhere((table) => table.actualTableName == name);

  /// Get the Dart spelling of the SQL column name [sql], as a stamp spells it.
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
