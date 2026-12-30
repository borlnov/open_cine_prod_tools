// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_replaced_value_recorder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_conflict_group_refused.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_groups.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_coupled_columns.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deleted_row_restore.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_ownership_references.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_work_rows.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:uuid/uuid.dart';

/// What the outcome of a decision to bring a deleted row back is stored as.
const _restoredOutcome = 'restore';

/// What the outcome of a decision to leave a row deleted is stored as.
const _leftDeletedOutcome = 'leaveDeleted';

/// The kinds of `sync_conflicts` that are about a column or a row rather than a passage.
const _fieldKinds = {
  OcptSyncConflictKind.fieldOverwritten,
  OcptSyncConflictKind.editVersusDelete,
  OcptSyncConflictKind.fieldJournal,
};

/// Read the conflicts about columns and rows, and decide them: the part of
/// `OcptConflictService` that is not about a screenplay's text.
///
/// A decision about a column is the same immutable row a passage's decision is
/// (`sync_conflict_decisions`, read through `ocptConflictVerdict`). **Keep** writes only that row.
/// **Take the other** and **edit** write the column through a stamped write first, in the same
/// transaction, and the decision carries the stamp of that write: two writes that come from
/// decisions about the same conflict, made apart, are then no new conflict, and the conflict is
/// open again (its decisions stand side by side, with different outcomes). Whether a write is
/// needed is a comparison of the outcome with the value the column holds now. Bringing back a
/// deleted row lifts every tombstone the deletion stamped with its own tick.
class OcptFieldConflictOps {
  /// Class constructor
  const OcptFieldConflictOps._();

  /// Load the conflicts about columns and rows of [database], with the display rules: a decided
  /// conflict is shown thirty days, an entry of the journal thirty days from its detection, and an
  /// open conflict as long as it waits. [now] defaults to the present.
  static Future<OcptFieldConflicts> load({
    required OcptProjectDatabase database,
    DateTime? now,
  }) async {
    final rows =
        await (database.select(database.ocptSyncConflictsTable)..where(
              (table) => table.isDeleted.not() & table.kind.isIn(_fieldKinds.map((k) => k.name)),
            ))
            .get();
    if (rows.isEmpty) {
      return const OcptFieldConflicts(conflicts: [], journal: []);
    }

    final ids = {for (final row in rows) row.id};
    final fieldConflictIds = database.selectOnly(database.ocptSyncConflictsTable)
      ..addColumns([database.ocptSyncConflictsTable.id])
      ..where(
        database.ocptSyncConflictsTable.isDeleted.not() &
            database.ocptSyncConflictsTable.kind.isIn(_fieldKinds.map((k) => k.name)),
      );
    final decisions = [
      for (final row
          in await (database.select(database.ocptSyncConflictDecisionsTable)..where(
                (table) => table.isDeleted.not() & table.conflictId.isInQuery(fieldConflictIds),
              ))
              .get())
        if (ids.contains(row.conflictId)) ?_decisionOf(row),
    ];
    final tables = {
      for (final table in ocptSynchronisedTables(database)) table.actualTableName: table,
    };
    final limit = (now ?? DateTime.now())
        .toUtc()
        .subtract(ocptResolvedConflictRetention)
        .millisecondsSinceEpoch;

    // Who wrote what is in place, from the stamp of each column the conflicts are about.
    final conflictedRowIds = database.selectOnly(database.ocptSyncConflictsTable)
      ..addColumns([database.ocptSyncConflictsTable.rowId])
      ..where(
        database.ocptSyncConflictsTable.isDeleted.not() &
            database.ocptSyncConflictsTable.kind.isIn(_fieldKinds.map((k) => k.name)),
      );
    final stampRows = await (database.select(
      database.ocptRowFieldVersionsTable,
    )..where((stamp) => stamp.rowId.isInQuery(conflictedRowIds))).get();
    final writers = {
      for (final stamp in stampRows)
        (stamp.targetTableName, stamp.rowId, stamp.columnName): stamp.deviceId,
    };

    // The rows in place, a table at a time.
    final rowIdsByTable = <String, Set<String>>{};
    for (final row in rows) {
      rowIdsByTable.putIfAbsent(row.targetTableName, () => {}).add(row.rowId);
    }
    final currentRows = <String, Map<String, Map<String, Object?>>>{};
    for (final entry in rowIdsByTable.entries) {
      final table = tables[entry.key];
      if (table != null) {
        currentRows[entry.key] = await OcptRawRowOps.readMany(
          database: database,
          table: table,
          rowIds: entry.value,
        );
      }
    }

    final conflicts = <OcptFieldConflict>[];
    final journal = <OcptFieldConflict>[];
    for (final row in rows..sort((a, b) => a.detectedAt.compareTo(b.detectedAt))) {
      final table = tables[row.targetTableName];
      final current = currentRows[row.targetTableName]?[row.rowId];
      final isEditVersusDelete = row.kind == OcptSyncConflictKind.editVersusDelete;
      final sqlColumn = table == null
          ? null
          : {
              for (final column in table.$columns) ocptDartFieldName(column.name): column.name,
            }[row.columnName];
      // Values written before days were stored in one form are read in it, so that the same day
      // is never two values.
      final currentValue = isEditVersusDelete || sqlColumn == null
          ? null
          : ocptCanonicalRawValue(row.targetTableName, row.columnName, current?[sqlColumn]);
      final isDeleted = current == null || current['is_deleted'] == 1;
      final winnerValue = isEditVersusDelete ? null : _decodedInStoredForm(row, row.winnerText);
      final loserValue = isEditVersusDelete ? null : _decodedInStoredForm(row, row.loserText);
      if (row.kind == OcptSyncConflictKind.fieldJournal &&
          ocptIsDayColumn(row.targetTableName, row.columnName) &&
          ocptSameFieldValue(winnerValue, loserValue)) {
        // One day written in two zones, told by an earlier build: there is nothing to tell.
        continue;
      }
      final own = [
        for (final decision in decisions)
          if (decision.conflictId == row.id) _inStoredForm(row, decision),
      ];
      final inPlace = ocptEncodeFieldValue(currentValue);
      final verdict = ocptConflictVerdict(
        own,
        isInText: (outcome) => isEditVersusDelete
            ? (outcome.outcomeText == _restoredOutcome) == !isDeleted
            : outcome.outcomeText == inPlace,
      );
      final lastDecided = own.isEmpty
          ? 0
          : own.map((decision) => decision.decidedAtMs).reduce((a, b) => a > b ? a : b);
      final isJournal = row.kind == OcptSyncConflictKind.fieldJournal;
      if (isJournal
          ? row.detectedAt.toUtc().millisecondsSinceEpoch < limit
          : !verdict.isOpen && lastDecided < limit) {
        continue;
      }

      final conflict = OcptFieldConflict(
        id: row.id,
        kind: row.kind,
        tableName: row.targetTableName,
        rowId: row.rowId,
        columnName: row.columnName,
        mode: ocptConflictModeOfRow(row.targetTableName, current),
        winnerValue: winnerValue,
        loserValue: loserValue,
        editedValues: isEditVersusDelete
            ? {
                for (final entry in ocptDecodeFieldValues(row.loserText).entries)
                  if (entry.key != ocptWorkValuesKey)
                    entry.key: ocptCanonicalRawValue(row.targetTableName, entry.key, entry.value),
              }
            : const {},
        workRows: isEditVersusDelete
            ? ocptWorkRowsOf(ocptDecodeFieldValues(row.loserText)[ocptWorkValuesKey])
            : const [],
        currentValue: currentValue,
        isRowDeleted: isDeleted,
        currentDeviceId: isEditVersusDelete
            ? ''
            : (writers[(row.targetTableName, row.rowId, row.columnName)] ?? ''),
        winnerDeviceId: row.winnerDeviceId,
        winnerVersion: row.winnerVersion,
        loserDeviceId: row.loserDeviceId,
        loserVersion: row.loserVersion,
        detectedAt: row.detectedAt.toUtc(),
        decisions: own,
        verdict: verdict,
      );
      (isJournal ? journal : conflicts).add(conflict);
    }

    return OcptFieldConflicts(conflicts: conflicts, journal: journal);
  }

  /// Write the decision [choice] about the conflict [conflictId] in [database]: the whole of it is
  /// one transaction, to be run inside the caller's.
  ///
  /// [editedValue] is the raw SQL value an [OcptConflictChoice.edit] puts in the column.
  /// [supersededColumns] (Dart spelling) are the columns a restore leaves alone because a newer
  /// edit of the same card writes them.
  /// [expectedStandingIds], when given, are the decisions the person saw standing: a conflict
  /// decided or reopened since answers [OcptConflictResolveOutcome.changed] and nothing is written.
  /// So does a column that holds, when [expectedInPlace] (the encoded value the person was shown in
  /// place) is given, another value than that one.
  ///
  /// Taking back a value of the journal also takes back, in the same call, the values of the
  /// columns coupled with it ([ocptCoupledColumns]) that the same overwrite (the same loser device
  /// and version) replaced and nobody decided. A column of the group that refuses throws
  /// [OcptConflictGroupRefused], which rolls the whole group back.
  static Future<OcptConflictResolveOutcome> resolve({
    required OcptProjectDatabase database,
    required String conflictId,
    required OcptConflictChoice choice,
    required String deviceId,
    Object? editedValue,
    String? takenDecisionId,
    List<String>? expectedStandingIds,
    String? expectedInPlace,
    Set<String> supersededColumns = const {},
    DateTime? now,
  }) async {
    final outcome = await _resolveOne(
      database: database,
      conflictId: conflictId,
      choice: choice,
      deviceId: deviceId,
      editedValue: editedValue,
      takenDecisionId: takenDecisionId,
      expectedStandingIds: expectedStandingIds,
      expectedInPlace: expectedInPlace,
      supersededColumns: supersededColumns,
      now: now,
    );
    if (outcome != OcptConflictResolveOutcome.resolved || choice != OcptConflictChoice.takeOther) {
      return outcome;
    }

    final conflict = await (database.select(
      database.ocptSyncConflictsTable,
    )..where((table) => table.id.equals(conflictId))).getSingleOrNull();
    if (conflict == null || conflict.kind != OcptSyncConflictKind.fieldJournal) {
      return outcome;
    }

    final coupled = {...ocptCoupledColumnsOf(conflict.targetTableName, conflict.columnName)}
      ..remove(conflict.columnName);
    if (coupled.isEmpty) {
      return outcome;
    }

    final siblings =
        await (database.select(database.ocptSyncConflictsTable)..where(
              (table) =>
                  table.isDeleted.not() &
                  table.kind.equals(OcptSyncConflictKind.fieldJournal.name) &
                  table.targetTableName.equals(conflict.targetTableName) &
                  table.rowId.equals(conflict.rowId) &
                  table.columnName.isIn(coupled) &
                  table.loserDeviceId.equals(conflict.loserDeviceId) &
                  table.loserVersion.equals(conflict.loserVersion),
            ))
            .get();
    for (final sibling in siblings) {
      final decided =
          await (database.select(database.ocptSyncConflictDecisionsTable)..where(
                (decision) => decision.conflictId.equals(sibling.id) & decision.isDeleted.not(),
              ))
              .get();
      if (decided.isNotEmpty) {
        continue;
      }

      final answered = await _resolveOne(
        database: database,
        conflictId: sibling.id,
        choice: choice,
        deviceId: deviceId,
        now: now,
      );
      if (answered != OcptConflictResolveOutcome.resolved) {
        throw OcptConflictGroupRefused(answered);
      }
    }

    return outcome;
  }

  /// Write the decision [choice] about one conflict, see [resolve].
  static Future<OcptConflictResolveOutcome> _resolveOne({
    required OcptProjectDatabase database,
    required String conflictId,
    required OcptConflictChoice choice,
    required String deviceId,
    Object? editedValue,
    String? takenDecisionId,
    List<String>? expectedStandingIds,
    String? expectedInPlace,
    Set<String> supersededColumns = const {},
    DateTime? now,
  }) async {
    final conflict = await (database.select(
      database.ocptSyncConflictsTable,
    )..where((table) => table.id.equals(conflictId) & table.isDeleted.not())).getSingleOrNull();
    if (conflict == null || !_fieldKinds.contains(conflict.kind)) {
      return OcptConflictResolveOutcome.nothingToResolve;
    }

    final tables = {
      for (final table in ocptSynchronisedTables(database)) table.actualTableName: table,
    };
    final table = tables[conflict.targetTableName];
    final current = table == null
        ? null
        : await OcptRawRowOps.read(database: database, table: table, rowId: conflict.rowId);
    if (table == null || current == null) {
      return OcptConflictResolveOutcome.nothingToResolve;
    }

    final isEditVersusDelete = conflict.kind == OcptSyncConflictKind.editVersusDelete;
    final keyColumns = {for (final column in table.$primaryKey) column.name};
    final isRowChoice =
        choice == OcptConflictChoice.restore || choice == OcptConflictChoice.leaveDeleted;
    final sqlNames = {
      for (final column in table.$columns) ocptDartFieldName(column.name): column.name,
    };
    if (isEditVersusDelete != isRowChoice ||
        (!isEditVersusDelete && !sqlNames.containsKey(conflict.columnName))) {
      return OcptConflictResolveOutcome.nothingToResolve;
    }

    final known = [
      for (final row in await (database.select(
        database.ocptSyncConflictDecisionsTable,
      )..where((t) => t.conflictId.equals(conflict.id))).get())
        if (_decisionOf(row) case final decision?) _inStoredForm(conflict, decision),
    ];
    final isDeleted = current['is_deleted'] == 1;
    final sqlColumn = sqlNames[conflict.columnName];
    final inPlaceValue = isEditVersusDelete || sqlColumn == null
        ? null
        : ocptCanonicalRawValue(conflict.targetTableName, conflict.columnName, current[sqlColumn]);
    final inPlace = ocptEncodeFieldValue(inPlaceValue);
    final verdict = ocptConflictVerdict(
      known,
      isInText: (outcome) => isEditVersusDelete
          ? (outcome.outcomeText == _restoredOutcome) == !isDeleted
          : outcome.outcomeText == inPlace,
    );
    if (expectedStandingIds != null &&
        !_sameIds(expectedStandingIds, [for (final d in verdict.standing) d.id])) {
      return OcptConflictResolveOutcome.changed;
    }

    if (!isEditVersusDelete &&
        isDeleted &&
        (choice == OcptConflictChoice.takeOther || choice == OcptConflictChoice.edit)) {
      // A row that was deleted since takes no value back: nothing is written.
      return OcptConflictResolveOutcome.rowDeleted;
    }

    if (expectedInPlace != null && !isEditVersusDelete && expectedInPlace != inPlace) {
      // The value in place is not the one the person was shown: somebody wrote it since.
      return OcptConflictResolveOutcome.changed;
    }

    final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
    var wrote = false;
    final String outcomeText;
    final String discardedText;

    if (isEditVersusDelete) {
      final isRestore = choice == OcptConflictChoice.restore;
      if (isRestore && !ocptCanRestoreDeletedRow(conflict.targetTableName)) {
        // A scene cut from the text has no heading to come back with: the card only leaves it
        // deleted.
        return OcptConflictResolveOutcome.nothingToResolve;
      }
      outcomeText = isRestore ? _restoredOutcome : _leftDeletedOutcome;
      discardedText = isRestore ? _leftDeletedOutcome : _restoredOutcome;
      if (isRestore) {
        var dead = <(String, String)>{};
        if (isDeleted) {
          final planned = await _planLift(database, tables, conflict);
          if (planned == null) {
            return OcptConflictResolveOutcome.parentStillDeleted;
          }
          dead = planned;
        }

        // The edit the card shows comes back with the row, where the row does not hold it: on a
        // live row too, since the card says what its editor wrote.
        final edits = <String, Object?>{};
        for (final MapEntry(key: dartColumn, value: told) in ocptDecodeFieldValues(
          conflict.loserText,
        ).entries) {
          final column = sqlNames[dartColumn];
          final value = ocptCanonicalRawValue(conflict.targetTableName, dartColumn, told);
          if (column != null &&
              !keyColumns.contains(column) &&
              !supersededColumns.contains(dartColumn) &&
              !_isAddress(conflict.targetTableName, column, value) &&
              !ocptSameFieldValue(
                ocptCanonicalRawValue(conflict.targetTableName, dartColumn, current[column]),
                value,
              ) &&
              !await _isWrittenSince(database, conflict, dartColumn)) {
            if (await _isDeadReference(
              database: database,
              tables: tables,
              tableName: conflict.targetTableName,
              column: column,
              value: value,
              alive: dead,
            )) {
              return OcptConflictResolveOutcome.referenceDeleted;
            }
            edits[column] = value;
          }
        }

        // What the edit replaces is told, as a write of a column that meets another is.
        await _recordReplaced(
          database: database,
          stamps: stamps,
          conflict: conflict,
          current: current,
          edits: edits,
          sqlNames: sqlNames,
          deviceId: deviceId,
          now: now,
        );
        await _write(database, tables, stamps, {
          for (final row in dead) row: {'is_deleted': 0},
        });
        await _write(database, tables, stamps, {(conflict.targetTableName, conflict.rowId): edits});
        wrote = dead.isNotEmpty || edits.isNotEmpty;
      } else if (!isRestore && !isDeleted) {
        // A row is live without a decision to bring it back when somebody else did: nothing here
        // says it may be deleted again.
        final restores = [
          for (final decision in verdict.standing)
            if (decision.choice == OcptConflictChoice.restore && decision.writeVersion > 0)
              decision,
        ];
        if (restores.isEmpty) {
          return OcptConflictResolveOutcome.changed;
        }
        final lifted = <(String, String)>{};
        for (final decision in restores) {
          for (final stamp in await _tickStamps(
            database,
            decision.writeDeviceId,
            decision.writeVersion,
          )) {
            if (_isLiftable(tables, stamp.targetTableName)) {
              lifted.add((stamp.targetTableName, stamp.rowId));
            }
          }
        }
        await _write(database, tables, stamps, {
          for (final row in lifted) row: {'is_deleted': 1},
        });
        wrote = lifted.isNotEmpty;
      }
    } else {
      final isOpen = verdict.phase == OcptConflictPhase.open;
      final others = [
        for (final candidate in verdict.candidates)
          if (candidate != verdict.located) candidate,
      ];
      final otherText = isOpen || conflict.kind == OcptSyncConflictKind.fieldJournal
          ? conflict.loserText
          : (others.where((d) => d.id == takenDecisionId).firstOrNull ?? others.firstOrNull)
                ?.outcomeText;
      final chosenText = switch (choice) {
        OcptConflictChoice.keep => inPlace,
        OcptConflictChoice.takeOther => otherText,
        _ => ocptEncodeFieldValue(editedValue),
      };
      final encodedOutcome = chosenText == null ? null : _encodedInStoredForm(conflict, chosenText);
      if (encodedOutcome == null) {
        return OcptConflictResolveOutcome.nothingToResolve;
      }
      if (choice != OcptConflictChoice.keep &&
          encodedOutcome != inPlace &&
          (keyColumns.contains(sqlColumn) ||
              _isAddress(
                conflict.targetTableName,
                sqlColumn!,
                ocptDecodeFieldValue(encodedOutcome),
              ))) {
        return OcptConflictResolveOutcome.nothingToResolve;
      }
      outcomeText = encodedOutcome;
      discardedText = choice == OcptConflictChoice.keep ? (otherText ?? '') : inPlace;
      if (choice != OcptConflictChoice.keep &&
          encodedOutcome != inPlace &&
          await _isDeadReference(
            database: database,
            tables: tables,
            tableName: conflict.targetTableName,
            column: sqlColumn!,
            value: ocptDecodeFieldValue(encodedOutcome),
            alive: const {},
          )) {
        return OcptConflictResolveOutcome.referenceDeleted;
      }
      if (choice != OcptConflictChoice.keep && encodedOutcome != inPlace) {
        await OcptRawRowOps.write(
          database: database,
          table: table,
          rowId: conflict.rowId,
          values: {sqlColumn!: ocptDecodeFieldValue(encodedOutcome)},
        );
        stamps.stampColumns(
          tableName: conflict.targetTableName,
          rowId: conflict.rowId,
          columnNames: [conflict.columnName],
        );
        wrote = true;
      }
    }

    final decisionId = const Uuid().v4();
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptSyncConflictDecisionsTable,
      rowId: decisionId,
      current: null,
      next: OcptSyncConflictDecisionRow(
        id: decisionId,
        conflictId: conflict.id,
        choice: choice.name,
        outcomeText: outcomeText,
        outcomeDigest: ocptTextDigest(outcomeText),
        discardedText: discardedText,
        deviceId: deviceId,
        decidedAt: (now ?? DateTime.now()).toUtc(),
        revisionId: '',
        replacedIds: ocptReplacedIdsFor(known).join(','),
        writeDeviceId: wrote ? deviceId : '',
        writeVersion: wrote ? stamps.version : 0,
        isDeleted: false,
      ),
      stamps: stamps,
    );
    await stamps.flush(database);

    return OcptConflictResolveOutcome.resolved;
  }

  /// Get the value the text [encoded] stands for in the column [conflict] is about, in the form
  /// this build stores it.
  static Object? _decodedInStoredForm(OcptSyncConflictRow conflict, String encoded) =>
      ocptCanonicalRawValue(
        conflict.targetTableName,
        conflict.columnName,
        ocptDecodeFieldValue(encoded),
      );

  /// Get the encoded value [text] of the column [conflict] is about, in the form this build stores
  /// it.
  static String _encodedInStoredForm(OcptSyncConflictRow conflict, String text) {
    final value = ocptDecodeFieldValue(text);
    final stored = _decodedInStoredForm(conflict, text);

    return stored == value ? text : ocptEncodeFieldValue(stored);
  }

  /// Get [decision] about [conflict] with its outcome in the form this build stores it, its digest
  /// with it: two decisions on one day, one made before days had one form, agree.
  static OcptConflictDecision _inStoredForm(
    OcptSyncConflictRow conflict,
    OcptConflictDecision decision,
  ) {
    final outcomeText = _encodedInStoredForm(conflict, decision.outcomeText);

    return outcomeText == decision.outcomeText
        ? decision
        : OcptConflictDecision(
            id: decision.id,
            conflictId: decision.conflictId,
            choice: decision.choice,
            outcomeText: outcomeText,
            outcomeDigest: ocptTextDigest(outcomeText),
            discardedText: decision.discardedText,
            deviceId: decision.deviceId,
            decidedAtMs: decision.decidedAtMs,
            revisionId: decision.revisionId,
            replacedIds: decision.replacedIds,
            writeDeviceId: decision.writeDeviceId,
            writeVersion: decision.writeVersion,
          );
  }

  /// Tell whether writing [value] in [column] of [tableName] would name a file of a computer's.
  /// A decision never does (ADR 0046): it would be stamped as this device's, which follows it,
  /// whoever the conflict says wrote it.
  static bool _isAddress(String tableName, String column, Object? value) =>
      tableName == 'assets' &&
      column == 'path' &&
      value is String &&
      ocptIsReferencedAssetPath(value);

  /// Get the stamps of the `isDeleted` column carrying the tick `(deviceId, version)`: the rows a
  /// deletion, or a restore, wrote in one go.
  static Future<List<OcptRowFieldVersionRow>> _tickStamps(
    OcptProjectDatabase database,
    String deviceId,
    int version,
  ) =>
      (database.select(database.ocptRowFieldVersionsTable)..where(
            (stamp) =>
                stamp.columnName.equals('isDeleted') &
                stamp.version.equals(version) &
                stamp.deviceId.equals(deviceId),
          ))
          .get();

  /// Write the values of [rows] (raw SQL values by SQL column name, for each `(table, row)`),
  /// stamped through [stamps].
  static Future<void> _write(
    OcptProjectDatabase database,
    Map<String, TableInfo<Table, Object?>> tables,
    OcptRowStampService stamps,
    Map<(String, String), Map<String, Object?>> rows,
  ) async {
    for (final MapEntry(key: (tableName, rowId), value: values) in rows.entries) {
      if (values.isEmpty) {
        continue;
      }
      await OcptRawRowOps.write(
        database: database,
        table: tables[tableName]!,
        rowId: rowId,
        values: values,
      );
      stamps.stampColumns(
        tableName: tableName,
        rowId: rowId,
        columnNames: [for (final column in values.keys) ocptDartFieldName(column)],
      );
    }
  }

  /// Tell whether a row of [tableName] is one a restore lifts and a deletion that is left stands
  /// for: a synchronised table the user edits, never a table that records history (the conflicts
  /// and their decisions, the revisions of a text, the facts of an erasure), which a decision
  /// itself writes in the very tick it lifts.
  static bool _isLiftable(Map<String, TableInfo<Table, Object?>> tables, String tableName) =>
      tables.containsKey(tableName) &&
      !tableName.startsWith('sync_') &&
      tableName != 'screenplay_revisions' &&
      tableName != 'person_erasures' &&
      tableName != 'scene_folds' &&
      tableName != 'dismissed_alerts' &&
      tableName != 'active_shots';

  /// Get the rows that bringing the row of [conflict] back lifts, among those that are deleted
  /// now, or null when the row cannot come back: a row it belongs to stays deleted. The tick is
  /// the one of the row's own tombstone as it stands, which a row deleted again carries newest.
  ///
  /// A deletion lifts every row its tick tombstoned, whose parent and children went with it. A
  /// project version restore tombstones every row the version does not hold in its one tick, and
  /// the rows it lifts are only the row, the rows it belongs to and the rows that belong to it
  /// (transitively) that fell in that tick: whether they can come back depends on that set alone.
  /// In both, only the row and those it belongs to can refuse the restore: any other row of the
  /// tick that also belongs to a row which stays deleted is left deleted.
  static Future<Set<(String, String)>?> _planLift(
    OcptProjectDatabase database,
    Map<String, TableInfo<Table, Object?>> tables,
    OcptSyncConflictRow conflict,
  ) async {
    final own =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (stamp) =>
                  stamp.targetTableName.equals(conflict.targetTableName) &
                  stamp.rowId.equals(conflict.rowId) &
                  stamp.columnName.equals('isDeleted'),
            ))
            .getSingleOrNull();
    final tick = own == null
        ? <OcptRowFieldVersionRow>[]
        : await _tickStamps(database, own.deviceId, own.version);
    final target = (conflict.targetTableName, conflict.rowId);
    final inTick = <(String, String)>{
      for (final stamp in tick)
        if (_isLiftable(tables, stamp.targetTableName)) (stamp.targetTableName, stamp.rowId),
      target,
    };

    final rows = <(String, String), Map<String, Object?>>{};
    for (final key in inTick) {
      final row = await OcptRawRowOps.read(
        database: database,
        table: tables[key.$1]!,
        rowId: key.$2,
      );
      if (row != null && row['is_deleted'] == 1) {
        rows[key] = row;
      }
    }
    final foreignKeys = <String, List<({String column, String parent, String to})>>{};
    // The rows a row belongs to, each with whether it is deleted now.
    Future<List<((String, String), bool)>> ownersOf((String, String) key) async {
      final row = rows[key]!;
      final keys = foreignKeys[key.$1] ??= [
        for (final foreignKey
            in await database.customSelect('PRAGMA foreign_key_list("${key.$1}")').get())
          (
            column: foreignKey.read<String>('from'),
            parent: foreignKey.read<String>('table'),
            to: foreignKey.readNullable<String>('to') ?? 'id',
          ),
      ];
      final owners = <((String, String), bool)>[];
      for (final foreignKey in keys) {
        final value = row[foreignKey.column];
        if (value == null ||
            !tables.containsKey(foreignKey.parent) ||
            !ocptIsOwnershipReference(key.$1, foreignKey.column)) {
          continue;
        }
        final parent = await database
            .customSelect(
              'SELECT id, is_deleted FROM "${foreignKey.parent}" WHERE "${foreignKey.to}" = ?',
              variables: [Variable<Object>(value)],
            )
            .getSingleOrNull();
        if (parent != null) {
          owners.add((
            (foreignKey.parent, parent.read<String>('id')),
            parent.read<bool>('is_deleted'),
          ));
        }
      }

      return owners;
    }

    final owned = {for (final key in rows.keys) key: await ownersOf(key)};
    var lifted = rows.keys.toSet();
    if (rows.containsKey(target)) {
      // The rows it belongs to that fell in the tick.
      final ancestors = {target};
      final queue = [target];
      while (queue.isNotEmpty) {
        for (final (owner, _) in owned[queue.removeLast()]!) {
          if (rows.containsKey(owner) && ancestors.add(owner)) {
            queue.add(owner);
          }
        }
      }

      // A restore takes the rows that belong to it too, and nothing else of its tick.
      if (conflict.isFromRestore) {
        final descendants = {target};
        var grew = true;
        while (grew) {
          grew = false;
          for (final entry in owned.entries) {
            if (!descendants.contains(entry.key) &&
                entry.value.any((owner) => descendants.contains(owner.$1))) {
              descendants.add(entry.key);
              grew = true;
            }
          }
        }
        lifted = {...ancestors, ...descendants};
      }

      // A row that came along and that also belongs to one which stays deleted stays deleted with
      // it: a link to a person erased since is left behind.
      var dropped = true;
      while (dropped) {
        dropped = false;
        for (final key in [...lifted]) {
          if (!ancestors.contains(key) &&
              owned[key]!.any((owner) => owner.$2 && !lifted.contains(owner.$1))) {
            lifted.remove(key);
            dropped = true;
          }
        }
      }
    }

    for (final key in lifted) {
      if (owned[key]!.any((owner) => owner.$2 && !lifted.contains(owner.$1))) {
        return null;
      }
    }

    return lifted;
  }

  /// Tell whether the column [dartColumn] of the row of [conflict] was written again by the device
  /// whose edit the conflict tells of, after that edit: the value in place is then a later edit of
  /// the same person, which bringing the older one back would replace.
  static Future<bool> _isWrittenSince(
    OcptProjectDatabase database,
    OcptSyncConflictRow conflict,
    String dartColumn,
  ) async {
    final stamp =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (stamp) =>
                  stamp.targetTableName.equals(conflict.targetTableName) &
                  stamp.rowId.equals(conflict.rowId) &
                  stamp.columnName.equals(dartColumn),
            ))
            .getSingleOrNull();

    return stamp != null &&
        stamp.deviceId == conflict.loserDeviceId &&
        stamp.version > conflict.loserVersion;
  }

  /// Tell the journal, or an open conflict for a long text, what the edit of an edit-versus-delete
  /// card [conflict] replaces in [current] (the row as it stands): the value that stays comes from
  /// this write, and the one it replaces from the stamp of the column now, so two replicas that
  /// decide alike write one row. Nothing is told for a column the policy ignores.
  static Future<void> _recordReplaced({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptSyncConflictRow conflict,
    required Map<String, Object?> current,
    required Map<String, Object?> edits,
    required Map<String, String> sqlNames,
    required String deviceId,
    required DateTime? now,
  }) async {
    final dartNames = {for (final entry in sqlNames.entries) entry.value: entry.key};
    for (final entry in edits.entries) {
      final column = dartNames[entry.key]!;
      await OcptReplacedValueRecorder.record(
        database: database,
        stamps: stamps,
        tableName: conflict.targetTableName,
        rowId: conflict.rowId,
        column: column,
        replaced: ocptCanonicalRawValue(conflict.targetTableName, column, current[entry.key]),
        value: entry.value,
        now: now,
      );
    }
  }

  /// Tell whether [value], put in [column] of [tableName], names a row that is deleted or missing
  /// and is not one of [alive]: a reference to follow, which a foreign key or `ocptSoftReferences`
  /// declares.
  static Future<bool> _isDeadReference({
    required OcptProjectDatabase database,
    required Map<String, TableInfo<Table, Object?>> tables,
    required String tableName,
    required String column,
    required Object? value,
    required Set<(String, String)> alive,
  }) async {
    var parentTable = ocptSoftReferences['$tableName.$column'];
    var to = 'id';
    if (parentTable == null && value != null) {
      for (final key
          in await database.customSelect('PRAGMA foreign_key_list("$tableName")').get()) {
        if (key.read<String>('from') == column) {
          parentTable = key.read<String>('table');
          to = key.readNullable<String>('to') ?? 'id';
        }
      }
    }

    var isDead = false;
    if (parentTable != null && value != null && tables.containsKey(parentTable)) {
      final parent = await database
          .customSelect(
            'SELECT is_deleted, id FROM "$parentTable" WHERE "$to" = ?',
            variables: [Variable<Object>(value)],
          )
          .getSingleOrNull();
      isDead =
          parent == null ||
          (parent.data['is_deleted'] == 1 &&
              !alive.contains((parentTable, parent.data['id'].toString())));
    }

    return isDead;
  }

  /// Tell whether the ids [a] and [b] are the same set.
  static bool _sameIds(List<String> a, List<String> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  /// Read the decision [row] as a model, or null when its choice is one this build does not know.
  static OcptConflictDecision? _decisionOf(OcptSyncConflictDecisionRow row) {
    final choice = OcptConflictChoice.values.asNameMap()[row.choice];
    if (choice == null) {
      return null;
    }

    return OcptConflictDecision(
      id: row.id,
      conflictId: row.conflictId,
      choice: choice,
      outcomeText: row.outcomeText,
      outcomeDigest: row.outcomeDigest,
      discardedText: row.discardedText,
      deviceId: row.deviceId,
      decidedAtMs: row.decidedAt.toUtc().millisecondsSinceEpoch,
      revisionId: row.revisionId,
      replacedIds: row.replacedIds.isEmpty ? const [] : row.replacedIds.split(','),
      writeDeviceId: row.writeDeviceId,
      writeVersion: row.writeVersion,
    );
  }
}
