// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_ownership_walker.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_ids.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fold_merged_tables.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_person_links.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_version.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_winner.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_version_coverage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_work_rows.dart';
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

  /// The device that wrote the stamp of the write set aside, which the id of the conflict derives
  /// from: the same on every replica, which [loserDeviceId] (who typed the text) may not be.
  final String loserStampDeviceId;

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
    required this.loserStampDeviceId,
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

  /// Get this candidate with the rows [work] (`table/id` each) told as what the editor added or
  /// changed inside the deleted row.
  _OcptDeleteCandidate withWork(Set<String> work) => _OcptDeleteCandidate(
    tableName: tableName,
    rowId: rowId,
    deleteDeviceId: deleteDeviceId,
    deleteVersion: deleteVersion,
    editDeviceId: editDeviceId,
    editVersion: editVersion,
    editedValues: {...editedValues, ocptWorkValuesKey: ocptWorkRowsText(work)},
    isFromRestore: isFromRestore,
  );
}

/// What one person did inside something another deleted, found before it is told.
class _OcptWork {
  /// The deleted row at the top of the chain the rows hang from.
  final OcptOwnedRowKey owner;

  /// The device that deleted it.
  final String deleteDeviceId;

  /// The version of the deletion.
  final int deleteVersion;

  /// The device that did the work.
  final String workerDeviceId;

  /// The highest version of the work.
  int workVersion;

  /// Tell whether the deletion was a project version restore's.
  final bool isFromRestore;

  /// The rows created or changed, as `table/id`.
  final Set<String> rows = {};

  /// Class constructor
  _OcptWork({
    required this.owner,
    required this.deleteDeviceId,
    required this.deleteVersion,
    required this.workerDeviceId,
    required this.workVersion,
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

  /// The ids of the conflicts [settle] wrote.
  final Set<String> recordedConflictIds = {};

  /// The topmost deleted owner found above a deleted row, by row.
  final Map<OcptOwnedRowKey, OcptOwnedRowKey> _topCache = {};

  /// What [ownQuietKind] answered, by version.
  final Map<int, OcptQuietTickKind?> _quietCache = {};

  /// The columns written apart, found so far.
  final List<_OcptFieldCandidate> _fields = [];

  /// The rows edited and deleted apart, by table and row.
  final Map<(String, String), _OcptDeleteCandidate> _deletes = {};

  /// The rows another device created or changed, which may sit inside something this replica
  /// deleted: the fresh stamps of each, by table and row.
  final Map<(String, String), List<OcptFieldStamp>> _workRows = {};

  /// The rows another device deleted in this changeset, by table and row.
  final Map<(String, String), OcptFieldStamp> _freshDeletes = {};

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
  /// name a column synchronised on this replica, [allLocalStamps] what it holds for the row.
  Future<void> observe({
    required TableInfo<Table, Object?> table,
    required String rowId,
    required List<OcptFieldStamp> incoming,
    required Map<String, OcptRowFieldVersionRow> allLocalStamps,
  }) async {
    if (!isActive) {
      return;
    }

    // A floor stamp is no write: neither the one that came nor the one held is told.
    final localStamps = {
      for (final entry in allLocalStamps.entries)
        if (entry.value.version != ocptFloorStampVersion) entry.key: entry.value,
    };
    final tableName = table.actualTableName;
    final fresh = [
      for (final stamp in incoming)
        if (stamp.deviceId != ownDeviceId &&
            stamp.version != ocptFloorStampVersion &&
            !isReplay(stamp))
          stamp,
    ];
    if (fresh.isEmpty) {
      return;
    }

    final writerKnows = changeset.knowledge?[ownDeviceId] ?? OcptVersionCoverage.empty;
    for (final stamp in fresh) {
      final kind = _incomingKind(stamp);
      if (stamp.columnName == _isDeletedField && _isTrue(stamp.value)) {
        // A deletion a save of the text wrote (a scene cut) is a person's: work added under it
        // apart is told. Only the engine's and a restore's are quiet.
        if (kind == null || kind == OcptQuietTickKind.derived) {
          _freshDeletes[(tableName, rowId)] = stamp;
        }
      } else if (kind == null) {
        _workRows.putIfAbsent((tableName, rowId), () => []).add(stamp);
      }
    }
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
      if (_isEngineWrite(tableName, incomingKind) || _isEngineWrite(tableName, localKind)) {
        continue;
      }

      final current = await currentRow();
      // What this replica holds may still be an earlier build's form of the same day.
      final localValue = ocptCanonicalRawValue(tableName, column, current?[sqlNames[column]]);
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
          winnerDeviceId: await _typistOf(
            tableName,
            rowId,
            column,
            incomingWins ? stamp.deviceId : local.deviceId,
            incomingWins ? stamp.version : local.version,
          ),
          winnerVersion: incomingWins ? stamp.version : local.version,
          winnerValue: incomingWins ? stamp.value : localValue,
          loserDeviceId: await _typistOf(
            tableName,
            rowId,
            column,
            incomingWins ? local.deviceId : stamp.deviceId,
            incomingWins ? local.version : stamp.version,
          ),
          loserStampDeviceId: incomingWins ? local.deviceId : stamp.deviceId,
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
        !_isEngineDeletion(tableName, _incomingKind(deleted))) {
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
          editedValues: {
            for (final column in edits.keys)
              column: ocptCanonicalRawValue(tableName, column, current?[sqlNames[column]]),
          },
          isFromRestore: _incomingKind(deleted) == OcptQuietTickKind.restore,
        );
      }
    } else if (isMine(localDelete) &&
        isDeletedHere &&
        !writerKnows.contains(localDelete!.version) &&
        !_isEngineDeletion(tableName, await _ownKind(localDelete.version))) {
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
    if (_fields.isEmpty && _deletes.isEmpty && _workRows.isEmpty && _freshDeletes.isEmpty) {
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

    for (final candidate in await _candidatesWithWork()) {
      if (await _isAboutErasedPerson(candidate.tableName, candidate.rowId, erased) ||
          !await _isStillDeletedBy(candidate)) {
        continue;
      }

      recordedDeletes.add((candidate.tableName, candidate.rowId));
      written += await _recordDeleteCard(stamps, candidate, detectedAt);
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
        loserDeviceId: candidate.loserStampDeviceId,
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

  /// Get the delete candidates found row by row, with the work other people did inside the rows
  /// they deleted: a row created or changed by a device that did not know of the deletion of a row
  /// it belongs to, which is told once, on the topmost deleted owner, for each deletion and each
  /// worker.
  ///
  /// Detected by the author of one of the two writes, as the edit of a deleted row is: this
  /// replica deleted and receives the work, or did the work and receives the deletion. A deletion
  /// the engine or a restore wrote is no person's, and a row that is itself deleted is no work.
  Future<List<_OcptDeleteCandidate>> _candidatesWithWork() async {
    final candidates = {
      for (final candidate in _deletes.values) _candidateId(candidate): candidate,
    };
    final works = <(String, String, String, String, int), _OcptWork>{};
    if (_workRows.isNotEmpty || _freshDeletes.isNotEmpty) {
      final walker = OcptOwnershipWalker(database: database, tablesByName: tablesByName);
      await _workUnderOwnDeletes(walker, works);
      await _ownWorkUnderFreshDeletes(walker, works);
    }
    for (final work in works.values) {
      final base = _OcptDeleteCandidate(
        tableName: work.owner.$1,
        rowId: work.owner.$2,
        deleteDeviceId: work.deleteDeviceId,
        deleteVersion: work.deleteVersion,
        editDeviceId: work.workerDeviceId,
        editVersion: work.workVersion,
        editedValues: const {},
        isFromRestore: work.isFromRestore,
      );
      final id = _candidateId(base);
      candidates[id] = (candidates[id] ?? base).withWork(work.rows);
    }

    return candidates.values.toList();
  }

  /// Write the card of [candidate] and answer how many rows it wrote.
  ///
  /// The card of an edit is written once. The one that lists work is the card of a deletion and a
  /// worker: work that comes to light later is added to it while it is open, and opens the card of
  /// the next round once it was decided, since a decision is about what it was shown.
  Future<int> _recordDeleteCard(
    OcptRowStampService stamps,
    _OcptDeleteCandidate candidate,
    DateTime detectedAt,
  ) async {
    final newWork = ocptWorkRowsOf(candidate.editedValues[ocptWorkValuesKey]);
    for (var round = 0; ; round++) {
      final id = ocptDeleteConflictId(
        tableName: candidate.tableName,
        rowId: candidate.rowId,
        deleteDeviceId: candidate.deleteDeviceId,
        deleteVersion: candidate.deleteVersion,
        editDeviceId: candidate.editDeviceId,
        round: round,
      );
      final existing = await (database.select(
        database.ocptSyncConflictsTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (existing == null) {
        return _insertIfAbsent(
          stamps,
          _deleteCardRow(
            id,
            candidate,
            detectedAt,
            await _typistOf(
              candidate.tableName,
              candidate.rowId,
              _isDeletedField,
              candidate.deleteDeviceId,
              candidate.deleteVersion,
            ),
          ),
        );
      }
      final told = ocptDecodeFieldValues(existing.loserText);
      final toldWork = ocptWorkRowsOf(told[ocptWorkValuesKey]);
      if (newWork.every(toldWork.contains)) {
        return 0;
      }
      final isDecided =
          (await database
                  .customSelect(
                    'SELECT 1 FROM sync_conflict_decisions WHERE conflict_id = ? LIMIT 1',
                    variables: [Variable<String>(id)],
                  )
                  .get())
              .isNotEmpty;
      if (isDecided) {
        continue;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptSyncConflictsTable,
        rowId: id,
        current: existing,
        next: existing.copyWith(
          loserText: ocptEncodeFieldValues({
            ...told,
            ocptWorkValuesKey: ocptWorkRowsText({...toldWork, ...newWork}),
          }),
          loserVersion: candidate.editVersion > existing.loserVersion
              ? candidate.editVersion
              : existing.loserVersion,
        ),
        stamps: stamps,
      );
      recordedConflictIds.add(id);

      return 1;
    }
  }

  /// Get the row of the card of [candidate], under [id].
  OcptSyncConflictRow _deleteCardRow(
    String id,
    _OcptDeleteCandidate candidate,
    DateTime detectedAt,
    String deleterDeviceId,
  ) => OcptSyncConflictRow(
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
    winnerDeviceId: deleterDeviceId,
    winnerVersion: candidate.deleteVersion,
    loserDeviceId: candidate.editDeviceId,
    loserVersion: candidate.editVersion,
    isFromRestore: candidate.isFromRestore,
    detectedAt: detectedAt,
    isDeleted: false,
  );

  /// Get the id of the conflict a delete candidate is told under.
  String _candidateId(_OcptDeleteCandidate candidate) => ocptDeleteConflictId(
    tableName: candidate.tableName,
    rowId: candidate.rowId,
    deleteDeviceId: candidate.deleteDeviceId,
    deleteVersion: candidate.deleteVersion,
    editDeviceId: candidate.editDeviceId,
  );

  /// Find the work this changeset brings inside rows this replica deleted.
  Future<void> _workUnderOwnDeletes(
    OcptOwnershipWalker walker,
    Map<(String, String, String, String, int), _OcptWork> works,
  ) async {
    final writerKnows = changeset.knowledge?[ownDeviceId] ?? OcptVersionCoverage.empty;
    final owners = await walker.deletedOwnersAbove(_workRows.keys);
    for (final MapEntry(key: row, value: deleted) in owners.entries) {
      for (final top in await _topmostOf(walker, deleted)) {
        final deletion = await _deletionStamp(top);
        if (deletion == null ||
            deletion.deviceId != ownDeviceId ||
            writerKnows.contains(deletion.version)) {
          continue;
        }
        final kind = await _ownKind(deletion.version);
        if (kind == OcptQuietTickKind.engine) {
          continue;
        }

        for (final stamp in _workRows[row]!) {
          final work = works.putIfAbsent(
            (top.$1, top.$2, ownDeviceId, stamp.deviceId, deletion.version),
            () => _OcptWork(
              owner: top,
              deleteDeviceId: ownDeviceId,
              deleteVersion: deletion.version,
              workerDeviceId: stamp.deviceId,
              workVersion: stamp.version,
              isFromRestore: kind == OcptQuietTickKind.restore,
            ),
          );
          work.rows.add('${row.$1}/${row.$2}');
          if (stamp.version > work.workVersion) {
            work.workVersion = stamp.version;
          }
        }
      }
    }
  }

  /// Find the work of this replica that sits inside rows the changeset deletes, and that their
  /// author had not seen.
  Future<void> _ownWorkUnderFreshDeletes(
    OcptOwnershipWalker walker,
    Map<(String, String, String, String, int), _OcptWork> works,
  ) async {
    if (_freshDeletes.isEmpty) {
      return;
    }

    final writerKnows = changeset.knowledge?[ownDeviceId] ?? OcptVersionCoverage.empty;
    // This replica's own writes the deleter had not seen: the only ones that can be work.
    final unseen =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (stamp) =>
                  stamp.deviceId.equals(ownDeviceId) &
                  stamp.version.isBiggerThanValue(writerKnows.prefix),
            ))
            .get();
    final workByRow = <(String, String), List<OcptRowFieldVersionRow>>{};
    for (final stamp in unseen) {
      if (writerKnows.contains(stamp.version) ||
          await _ownKind(stamp.version) != null ||
          (stamp.columnName == _isDeletedField)) {
        continue;
      }
      workByRow.putIfAbsent((stamp.targetTableName, stamp.rowId), () => []).add(stamp);
    }
    if (workByRow.isEmpty) {
      return;
    }

    // One climb for all the rows, whatever the number of rows the changeset deletes.
    final owners = await walker.deletedOwnersAbove(workByRow.keys);
    final stillDeleted = <OcptOwnedRowKey, bool>{};
    for (final MapEntry(key: row, value: deleted) in owners.entries) {
      for (final top in await _topmostOf(walker, deleted)) {
        final deleteStamp = _freshDeletes[top];
        if (deleteStamp == null) {
          continue;
        }
        final isStillDeleted = stillDeleted[top] ??= await _isDeletedBy(
          top.$1,
          top.$2,
          deleteStamp.deviceId,
          deleteStamp.version,
        );
        if (!isStillDeleted) {
          continue;
        }

        for (final stamp in workByRow[row]!) {
          final work = works.putIfAbsent(
            (top.$1, top.$2, deleteStamp.deviceId, ownDeviceId, deleteStamp.version),
            () => _OcptWork(
              owner: top,
              deleteDeviceId: deleteStamp.deviceId,
              deleteVersion: deleteStamp.version,
              workerDeviceId: ownDeviceId,
              workVersion: stamp.version,
              isFromRestore: _incomingKind(deleteStamp) == OcptQuietTickKind.restore,
            ),
          );
          work.rows.add('${row.$1}/${row.$2}');
          if (stamp.version > work.workVersion) {
            work.workVersion = stamp.version;
          }
        }
      }
    }
  }

  /// Get the topmost deleted owner above each of [deleted], without repeats.
  Future<Set<OcptOwnedRowKey>> _topmostOf(
    OcptOwnershipWalker walker,
    Set<OcptOwnedRowKey> deleted,
  ) async {
    final tops = <OcptOwnedRowKey>{};
    for (final owner in deleted) {
      tops.add(_topCache[owner] ??= await walker.topmostDeleted(owner));
    }

    return tops;
  }

  /// Get the stamp of the tombstone of [row], or null when it holds none.
  Future<OcptRowFieldVersionRow?> _deletionStamp(OcptOwnedRowKey row) =>
      (database.select(database.ocptRowFieldVersionsTable)..where(
            (stamp) =>
                stamp.targetTableName.equals(row.$1) &
                stamp.rowId.equals(row.$2) &
                stamp.columnName.equals(_isDeletedField),
          ))
          .getSingleOrNull();

  /// Tell whether the row [rowId] of [tableName] is deleted now by the stamp
  /// `(deviceId, version)`.
  Future<bool> _isDeletedBy(String tableName, String rowId, String deviceId, int version) async {
    final stamp = await _deletionStamp((tableName, rowId));

    return stamp != null &&
        stamp.deviceId == deviceId &&
        stamp.version == version &&
        await _isRowDeleted(tableName, rowId);
  }

  /// Tell whether the row [rowId] of [tableName] is a deleted one.
  Future<bool> _isRowDeleted(String tableName, String rowId) async {
    final table = tablesByName[tableName];
    final row = table == null
        ? null
        : await OcptRawRowOps.read(database: database, table: table, rowId: rowId);

    return _isTrue(row?['is_deleted']);
  }

  /// Get the device to name for the write of [deviceId]'s stamp of [version] on a column of a row
  /// of [tableName]: who typed the text when the stamp is this replica's own fold's, [deviceId]
  /// otherwise.
  Future<String> _typistOf(
    String tableName,
    String rowId,
    String column,
    String deviceId,
    int version,
  ) async {
    if (deviceId != ownDeviceId || !ocptFoldMergedTables.contains(tableName)) {
      return deviceId;
    }
    final recorded =
        await (database.select(database.ocptFoldTypistsTable)..where(
              (row) =>
                  row.deviceId.equals(deviceId) &
                  row.version.equals(version) &
                  row.targetTableName.equals(tableName) &
                  row.rowId.equals(rowId) &
                  row.columnName.equals(column),
            ))
            .getSingleOrNull();

    return recorded?.typistDeviceId ?? deviceId;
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

  /// Tell whether a deletion of [kind] of a row of [tableName] is the engine's: a deletion a save
  /// of the text wrote is a person's, which work added apart under it is told on.
  static bool _isEngineDeletion(String tableName, OcptQuietTickKind? kind) =>
      kind == OcptQuietTickKind.engine && !ocptFoldMergedTables.contains(tableName);

  /// Tell whether a write of [kind] to a row of [tableName] is one the engine or a text save made
  /// for itself, and no person's own writing of a row.
  ///
  /// What a fold of two scenes writes to the one-per-scene rows holding what people typed
  /// ([ocptFoldMergedTables]) is not: it overwrites or tombstones their notes, which a concurrent
  /// edit must never lose silently, so it is told like a person's.
  static bool _isEngineWrite(String tableName, OcptQuietTickKind? kind) =>
      kind == OcptQuietTickKind.derived ||
      (kind == OcptQuietTickKind.engine && !ocptFoldMergedTables.contains(tableName));

  /// Tell whether the raw SQL value [value] is a true boolean.
  static bool _isTrue(Object? value) => value == 1 || value == true;
}
