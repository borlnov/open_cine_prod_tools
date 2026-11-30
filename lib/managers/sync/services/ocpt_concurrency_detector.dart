// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_ids.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_person_links.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_winner.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_version_coverage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/types/ocpt_quiet_tick_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

/// The dart spelling of the tombstone column a stamp names.
const _isDeletedField = 'isDeleted';

/// Two writes of one column that neither writer knew of the other.
class _OcptFieldCandidate {
  /// The SQL name of the table of the row.
  final String tableName;

  /// The id of the row.
  final String rowId;

  /// The column, spelt as a stamp spells it.
  final String columnName;

  /// What two concurrent writes of the column mean.
  final OcptConflictFieldPolicy policy;

  /// Tell whether the entry is told in the journal whatever the policy says.
  final bool isJournalOnly;

  /// The device whose write stayed.
  final String winnerDeviceId;

  /// The version the write that stayed was stamped with.
  final int winnerVersion;

  /// The value that stayed.
  final Object? winnerValue;

  /// The device whose write was set aside.
  final String loserDeviceId;

  /// The version the write set aside was stamped with.
  final int loserVersion;

  /// The value that was set aside.
  final Object? loserValue;

  /// Class constructor
  const _OcptFieldCandidate({
    required this.tableName,
    required this.rowId,
    required this.columnName,
    required this.policy,
    required this.isJournalOnly,
    required this.winnerDeviceId,
    required this.winnerVersion,
    required this.winnerValue,
    required this.loserDeviceId,
    required this.loserVersion,
    required this.loserValue,
  });
}

/// A row one replica deleted and the other edited, without either knowing of the other.
class _OcptDeleteCandidate {
  /// The SQL name of the table of the row.
  final String tableName;

  /// The id of the row.
  final String rowId;

  /// The device that deleted the row.
  final String deleteDeviceId;

  /// The version the deletion was stamped with.
  final int deleteVersion;

  /// The device that edited the row.
  final String editDeviceId;

  /// The highest version the edits were stamped with.
  final int editVersion;

  /// The columns the edit changed, by Dart column name, with the value it gave them.
  final Map<String, Object?> editedValues;

  /// Tell whether the deletion was a project version restore's.
  final bool isFromRestore;

  /// Class constructor
  const _OcptDeleteCandidate({
    required this.tableName,
    required this.rowId,
    required this.deleteDeviceId,
    required this.deleteVersion,
    required this.editDeviceId,
    required this.editVersion,
    required this.editedValues,
    required this.isFromRestore,
  });
}

/// Find the concurrent writes of one incoming changeset, and settle them once it is applied.
///
/// Two writes of a column are concurrent when neither writer had seen the other's: the replica that
/// holds one (a stamp it wrote itself) detects it on receiving the other, and the winner stays the
/// one `ocptIncomingStampWins` picks, so nothing changes in what converges; what changes is that
/// the value that loses is recorded in `sync_conflicts` (a long text to decide, a short value in
/// the journal, an edit meeting a delete as one conflict about the row) under an id derived from
/// the stamp that lost, so two replicas that detect it write one row.
///
/// Candidates are collected while the rows are overlaid ([observe]) and settled **after** every row
/// of the changeset, the decisions it carries included, is applied ([settle]), in the same
/// transaction. Nothing is detected for a changeset that does not say what its writer had seen
/// (an older build's), for a write already applied (a replay), for equal values, and never for what
/// the engine wrote for itself (quiet ticks): a restore is told in the journal and never as a
/// card.
class OcptConcurrencyDetector {
  /// The project file.
  final OcptProjectDatabase database;

  /// The device this replica writes as.
  final String ownDeviceId;

  /// The changeset being applied.
  final OcptChangeset changeset;

  /// What this replica had applied of each device before the changeset.
  final Map<String, OcptVersionCoverage> before;

  /// Resolves what the writes of a version of this replica's own stamps were, when they were no
  /// person's edit: read only for the versions a candidate concerns.
  final Future<OcptQuietTickKind?> Function(int version) ownQuietKind;

  /// Resolves the tables by SQL name.
  final Map<String, TableInfo<Table, Object?>> tablesByName;

  /// What [ownQuietKind] answered, by version.
  final Map<int, OcptQuietTickKind?> _quietCache = {};

  /// The columns written apart, found so far.
  final List<_OcptFieldCandidate> _fields = [];

  /// The rows edited and deleted apart, by table and row.
  final Map<(String, String), _OcptDeleteCandidate> _deletes = {};

  /// The ids of the conflicts [settle] wrote.
  final Set<String> recordedConflictIds = {};

  /// Tell whether the changeset says what its writer had seen, which detection needs.
  bool get isActive => changeset.knowledge != null;

  /// Class constructor
  OcptConcurrencyDetector({
    required this.database,
    required this.ownDeviceId,
    required this.changeset,
    required this.before,
    required this.ownQuietKind,
    required this.tablesByName,
  });

  /// Tell whether the write of [stamp] was already applied.
  bool isReplay(OcptFieldStamp stamp) => before[stamp.deviceId]?.contains(stamp.version) ?? false;

  /// Look at one row group of the changeset, before it is overlaid: [incoming] are the stamps that
  /// name a column synchronised on this replica, [localStamps] what it holds for the row.
  Future<void> observe({
    required TableInfo<Table, Object?> table,
    required String rowId,
    required List<OcptFieldStamp> incoming,
    required Map<String, OcptRowFieldVersionRow> localStamps,
  }) async {
    if (!isActive) {
      return;
    }

    final tableName = table.actualTableName;
    final fresh = [
      for (final stamp in incoming)
        if (stamp.deviceId != ownDeviceId && !isReplay(stamp)) stamp,
    ];
    if (fresh.isEmpty) {
      return;
    }

    final writerKnows = changeset.knowledge?[ownDeviceId] ?? OcptVersionCoverage.empty;
    final sqlNames = {
      for (final column in table.$columns) ocptDartFieldName(column.name): column.name,
    };
    Map<String, Object?>? row;
    var isRowRead = false;
    Future<Map<String, Object?>?> currentRow() async {
      if (!isRowRead) {
        row = await OcptRawRowOps.read(database: database, table: table, rowId: rowId);
        isRowRead = true;
      }

      return row;
    }

    bool isMine(OcptRowFieldVersionRow? stamp) => stamp != null && stamp.deviceId == ownDeviceId;

    // The same column written on both sides.
    for (final stamp in fresh) {
      final column = stamp.columnName;
      final policy = ocptConflictPolicyOf(tableName, column);
      if (column == _isDeletedField || policy == OcptConflictFieldPolicy.ignored) {
        continue;
      }
      final local = localStamps[column];
      if (!isMine(local) || writerKnows.contains(local!.version)) {
        continue;
      }
      final incomingKind = _incomingKind(stamp);
      final localKind = await _ownKind(local.version);
      if (incomingKind == OcptQuietTickKind.engine || localKind == OcptQuietTickKind.engine) {
        continue;
      }

      final current = await currentRow();
      final localValue = current?[sqlNames[column]];
      if (ocptSameFieldValue(localValue, stamp.value)) {
        continue;
      }

      final incomingWins = ocptIncomingStampWins(
        incomingVersion: stamp.version,
        incomingDeviceId: stamp.deviceId,
        localVersion: local.version,
        localDeviceId: local.deviceId,
      );
      _fields.add(
        _OcptFieldCandidate(
          tableName: tableName,
          rowId: rowId,
          columnName: column,
          policy: policy,
          isJournalOnly:
              incomingKind == OcptQuietTickKind.restore || localKind == OcptQuietTickKind.restore,
          winnerDeviceId: incomingWins ? stamp.deviceId : local.deviceId,
          winnerVersion: incomingWins ? stamp.version : local.version,
          winnerValue: incomingWins ? stamp.value : localValue,
          loserDeviceId: incomingWins ? local.deviceId : stamp.deviceId,
          loserVersion: incomingWins ? local.version : stamp.version,
          loserValue: incomingWins ? localValue : stamp.value,
        ),
      );
    }

    // An edit meeting a delete: whichever of the two replicas receives the other's write second
    // raises the one conflict about the row (both write the same row). A replica that deleted a
    // row it had itself edited has none: it knew its own edit.
    final deleted = fresh.where((stamp) => stamp.columnName == _isDeletedField).firstOrNull;
    final localDelete = localStamps[_isDeletedField];
    final current = await currentRow();
    final isDeletedHere = _isTrue(current?[sqlNames[_isDeletedField]]);
    if (deleted != null &&
        _isTrue(deleted.value) &&
        _incomingKind(deleted) != OcptQuietTickKind.engine) {
      final edits = <String, OcptRowFieldVersionRow>{};
      for (final entry in localStamps.entries) {
        if (entry.key != _isDeletedField &&
            ocptIsEditableColumn(tableName, entry.key) &&
            isMine(entry.value) &&
            !writerKnows.contains(entry.value.version) &&
            await _ownKind(entry.value.version) == null) {
          edits[entry.key] = entry.value;
        }
      }
      if (!(isMine(localDelete) && isDeletedHere) && edits.isNotEmpty) {
        _deletes[(tableName, rowId)] = _OcptDeleteCandidate(
          tableName: tableName,
          rowId: rowId,
          deleteDeviceId: deleted.deviceId,
          deleteVersion: deleted.version,
          editDeviceId: ownDeviceId,
          editVersion: edits.values.map((s) => s.version).reduce((a, b) => a > b ? a : b),
          editedValues: {for (final column in edits.keys) column: current?[sqlNames[column]]},
          isFromRestore: _incomingKind(deleted) == OcptQuietTickKind.restore,
        );
      }
    } else if (isMine(localDelete) &&
        isDeletedHere &&
        !writerKnows.contains(localDelete!.version) &&
        await _ownKind(localDelete.version) != OcptQuietTickKind.engine) {
      final edits = [
        for (final stamp in fresh)
          if (stamp.columnName != _isDeletedField &&
              ocptIsEditableColumn(tableName, stamp.columnName) &&
              _incomingKind(stamp) == null)
            stamp,
      ];
      if (edits.isNotEmpty) {
        _deletes[(tableName, rowId)] = _OcptDeleteCandidate(
          tableName: tableName,
          rowId: rowId,
          deleteDeviceId: ownDeviceId,
          deleteVersion: localDelete.version,
          editDeviceId: edits.first.deviceId,
          editVersion: edits.map((s) => s.version).reduce((a, b) => a > b ? a : b),
          editedValues: {for (final stamp in edits) stamp.columnName: stamp.value},
          isFromRestore: await _ownKind(localDelete.version) == OcptQuietTickKind.restore,
        );
      }
    }
  }

  /// Record what [observe] found, now that every row of the changeset is applied: the conflicts
  /// and journal entries, written once each (a row already there is left alone), and stamped as
  /// this replica's own. Answers how many rows it wrote.
  Future<int> settle({DateTime? now}) async {
    if (_fields.isEmpty && _deletes.isEmpty) {
      return 0;
    }

    final stamps = await OcptRowStampService.seed(database: database, deviceId: ownDeviceId);
    final erased = {
      for (final row in await database.customSelect('SELECT person_id FROM person_erasures').get())
        row.read<String>('person_id'),
    };
    final recordedDeletes = <(String, String)>{};
    final detectedAt = (now ?? DateTime.now()).toUtc();
    var written = 0;

    for (final candidate in _deletes.values) {
      if (await _isAboutErasedPerson(candidate.tableName, candidate.rowId, erased) ||
          !await _isStillDeletedBy(candidate)) {
        continue;
      }

      final id = ocptDeleteConflictId(
        tableName: candidate.tableName,
        rowId: candidate.rowId,
        deleteDeviceId: candidate.deleteDeviceId,
        deleteVersion: candidate.deleteVersion,
        editDeviceId: candidate.editDeviceId,
      );
      recordedDeletes.add((candidate.tableName, candidate.rowId));
      written += await _insertIfAbsent(
        stamps,
        OcptSyncConflictRow(
          id: id,
          kind: OcptSyncConflictKind.editVersusDelete,
          targetTableName: candidate.tableName,
          rowId: candidate.rowId,
          columnName: '',
          screenplayId: '',
          revisionId: '',
          stepId: '',
          startLine: 0,
          baseText: '',
          winnerText: '',
          loserText: ocptEncodeFieldValues(candidate.editedValues),
          contextBefore: '',
          contextAfter: '',
          winnerDeviceId: candidate.deleteDeviceId,
          winnerVersion: candidate.deleteVersion,
          loserDeviceId: candidate.editDeviceId,
          loserVersion: candidate.editVersion,
          isFromRestore: candidate.isFromRestore,
          detectedAt: detectedAt,
          isDeleted: false,
        ),
      );
    }

    for (final candidate in _fields) {
      if (recordedDeletes.contains((candidate.tableName, candidate.rowId)) ||
          await _isAboutErasedPerson(candidate.tableName, candidate.rowId, erased) ||
          await _isFromTheSameConflict(candidate)) {
        continue;
      }

      final id = ocptFieldConflictId(
        tableName: candidate.tableName,
        rowId: candidate.rowId,
        columnName: candidate.columnName,
        loserDeviceId: candidate.loserDeviceId,
        loserVersion: candidate.loserVersion,
      );
      final isLong =
          candidate.policy == OcptConflictFieldPolicy.longText && !candidate.isJournalOnly;
      written += await _insertIfAbsent(
        stamps,
        OcptSyncConflictRow(
          id: id,
          kind: isLong ? OcptSyncConflictKind.fieldOverwritten : OcptSyncConflictKind.fieldJournal,
          targetTableName: candidate.tableName,
          rowId: candidate.rowId,
          columnName: candidate.columnName,
          screenplayId: '',
          revisionId: '',
          stepId: '',
          startLine: 0,
          baseText: '',
          winnerText: ocptEncodeFieldValue(candidate.winnerValue),
          loserText: ocptEncodeFieldValue(candidate.loserValue),
          contextBefore: '',
          contextAfter: '',
          winnerDeviceId: candidate.winnerDeviceId,
          winnerVersion: candidate.winnerVersion,
          loserDeviceId: candidate.loserDeviceId,
          loserVersion: candidate.loserVersion,
          isFromRestore: false,
          detectedAt: detectedAt,
          isDeleted: false,
        ),
      );
    }

    await stamps.flush(database);

    return written;
  }

  /// Get what the write of this replica's own stamp of [version] was, when it was no edit.
  Future<OcptQuietTickKind?> _ownKind(int version) async {
    if (!_quietCache.containsKey(version)) {
      _quietCache[version] = await ownQuietKind(version);
    }

    return _quietCache[version];
  }

  /// Get what the write of [stamp] was, when it was no person's edit: from the changeset.
  OcptQuietTickKind? _incomingKind(OcptFieldStamp stamp) {
    final name = changeset.quietTicks[stamp.version];

    return name == null ? null : OcptQuietTickKind.values.asNameMap()[name];
  }

  /// Write [row] when no conflict has its id, and answer how many rows it wrote.
  Future<int> _insertIfAbsent(OcptRowStampService stamps, OcptSyncConflictRow row) async {
    final existing = await (database.select(
      database.ocptSyncConflictsTable,
    )..where((table) => table.id.equals(row.id))).getSingleOrNull();
    if (existing != null) {
      return 0;
    }

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptSyncConflictsTable,
      rowId: row.id,
      current: null,
      next: row,
      stamps: stamps,
    );
    recordedConflictIds.add(row.id);

    return 1;
  }

  /// Tell whether the row of [candidate] is deleted now by the very stamp that was met.
  Future<bool> _isStillDeletedBy(_OcptDeleteCandidate candidate) async {
    final table = tablesByName[candidate.tableName];
    final stamp =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (stamps) =>
                  stamps.targetTableName.equals(candidate.tableName) &
                  stamps.rowId.equals(candidate.rowId) &
                  stamps.columnName.equals(_isDeletedField),
            ))
            .getSingleOrNull();
    if (table == null || stamp == null) {
      return false;
    }
    final row = await OcptRawRowOps.read(database: database, table: table, rowId: candidate.rowId);

    return _isTrue(row?['is_deleted']) &&
        stamp.deviceId == candidate.deleteDeviceId &&
        stamp.version == candidate.deleteVersion;
  }

  /// Tell whether the row [rowId] of [tableName] is a person of [erased], or one only they own.
  Future<bool> _isAboutErasedPerson(String tableName, String rowId, Set<String> erased) async {
    final column = ocptPersonOwnedColumns[tableName];
    final table = tablesByName[tableName];
    var isAbout = tableName == 'people' && erased.contains(rowId);
    if (erased.isNotEmpty && column != null && table != null) {
      final row = await OcptRawRowOps.read(database: database, table: table, rowId: rowId);
      isAbout = erased.contains(row?[column]);
    }

    return isAbout;
  }

  /// Tell whether both writes of [candidate] are the writes of decisions about one column: two
  /// decisions made apart reopen their conflict, which is not a conflict of its own. Decisions
  /// about two conflicts of the same column count, since the column is what they decide.
  Future<bool> _isFromTheSameConflict(_OcptFieldCandidate candidate) async {
    Future<Set<(String, String, String)>> decidedBy(String deviceId, int version) async {
      final rows = await database
          .customSelect(
            'SELECT c.target_table_name AS t, c.row_id AS r, c.column_name AS c '
            'FROM sync_conflict_decisions d JOIN sync_conflicts c ON c.id = d.conflict_id '
            'WHERE d.write_device_id = ? AND d.write_version = ? AND d.is_deleted = 0',
            variables: [Variable<String>(deviceId), Variable<int>(version)],
          )
          .get();

      return {
        for (final row in rows)
          (row.read<String>('t'), row.read<String>('r'), row.read<String>('c')),
      };
    }

    final winner = await decidedBy(candidate.winnerDeviceId, candidate.winnerVersion);
    var isSame = false;
    if (winner.isNotEmpty) {
      final loser = await decidedBy(candidate.loserDeviceId, candidate.loserVersion);
      isSame = winner.intersection(loser).isNotEmpty;
    }

    return isSame;
  }

  /// Tell whether the raw SQL value [value] is a true boolean.
  static bool _isTrue(Object? value) => value == 1 || value == true;
}
