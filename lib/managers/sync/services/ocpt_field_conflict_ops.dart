// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_groups.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_ownership_references.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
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
    final decisions = [
      for (final row in await (database.select(
        database.ocptSyncConflictDecisionsTable,
      )..where((table) => table.isDeleted.not())).get())
        if (ids.contains(row.conflictId)) ?_decisionOf(row),
    ];
    final tables = {
      for (final table in ocptSynchronisedTables(database)) table.actualTableName: table,
    };
    final limit = (now ?? DateTime.now())
        .toUtc()
        .subtract(ocptResolvedConflictRetention)
        .millisecondsSinceEpoch;

    final conflicts = <OcptFieldConflict>[];
    final journal = <OcptFieldConflict>[];
    for (final row in rows..sort((a, b) => a.detectedAt.compareTo(b.detectedAt))) {
      final table = tables[row.targetTableName];
      final current = table == null
          ? null
          : await OcptRawRowOps.read(database: database, table: table, rowId: row.rowId);
      final isEditVersusDelete = row.kind == OcptSyncConflictKind.editVersusDelete;
      final sqlColumn = table == null
          ? null
          : {
              for (final column in table.$columns) ocptDartFieldName(column.name): column.name,
            }[row.columnName];
      final currentValue = isEditVersusDelete || sqlColumn == null ? null : current?[sqlColumn];
      final isDeleted = current == null || current['is_deleted'] == 1;
      final own = [
        for (final decision in decisions)
          if (decision.conflictId == row.id) decision,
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
        mode: ocptConflictModeOfTable(row.targetTableName),
        winnerValue: isEditVersusDelete ? null : ocptDecodeFieldValue(row.winnerText),
        loserValue: isEditVersusDelete ? null : ocptDecodeFieldValue(row.loserText),
        editedValues: isEditVersusDelete ? ocptDecodeFieldValues(row.loserText) : const {},
        currentValue: currentValue,
        isRowDeleted: isDeleted,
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
  /// [expectedStandingIds], when given, are the decisions the person saw standing: a conflict
  /// decided or reopened since answers [OcptConflictResolveOutcome.changed] and nothing is written.
  static Future<OcptConflictResolveOutcome> resolve({
    required OcptProjectDatabase database,
    required String conflictId,
    required OcptConflictChoice choice,
    required String deviceId,
    Object? editedValue,
    String? takenDecisionId,
    List<String>? expectedStandingIds,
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
        ?_decisionOf(row),
    ];
    final isDeleted = current['is_deleted'] == 1;
    final sqlColumn = sqlNames[conflict.columnName];
    final inPlaceValue = isEditVersusDelete || sqlColumn == null ? null : current[sqlColumn];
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

    final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
    var wrote = false;
    final String outcomeText;
    final String discardedText;

    if (isEditVersusDelete) {
      final isRestore = choice == OcptConflictChoice.restore;
      outcomeText = isRestore ? _restoredOutcome : _leftDeletedOutcome;
      discardedText = isRestore ? _leftDeletedOutcome : _restoredOutcome;
      if (isRestore && isDeleted) {
        final dead = await _planLift(database, tables, conflict);
        if (dead == null) {
          return OcptConflictResolveOutcome.parentStillDeleted;
        }

        // The edit the card shows comes back with the row, where the row does not hold it.
        final edits = <String, Object?>{};
        for (final entry in ocptDecodeFieldValues(conflict.loserText).entries) {
          final column = sqlNames[entry.key];
          if (column != null && !ocptSameFieldValue(current[column], entry.value)) {
            if (await _isDeadReference(
              database: database,
              tables: tables,
              tableName: conflict.targetTableName,
              column: column,
              value: entry.value,
              alive: dead,
            )) {
              return OcptConflictResolveOutcome.referenceDeleted;
            }
            edits[column] = entry.value;
          }
        }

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
            if (tables.containsKey(stamp.targetTableName)) {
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
      final encodedOutcome = switch (choice) {
        OcptConflictChoice.keep => inPlace,
        OcptConflictChoice.takeOther => otherText,
        _ => ocptEncodeFieldValue(editedValue),
      };
      if (encodedOutcome == null) {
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

  /// Get the rows that are deleted by the very tick that deleted the row of [conflict] now, and
  /// that bringing it back lifts, or null, when one of them belongs to a row that stays deleted: it
  /// cannot be restored on its own. The tick is the one of the row's own tombstone as it stands,
  /// which a row deleted again carries newest.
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
    final targets = <(String, String)>{
      for (final stamp in tick)
        if (tables.containsKey(stamp.targetTableName)) (stamp.targetTableName, stamp.rowId),
      (conflict.targetTableName, conflict.rowId),
    };

    final dead = <(String, String)>{};
    for (final (tableName, rowId) in targets) {
      final row = await OcptRawRowOps.read(
        database: database,
        table: tables[tableName]!,
        rowId: rowId,
      );
      if (row != null && row['is_deleted'] == 1) {
        dead.add((tableName, rowId));
      }
    }

    var isLiftable = true;
    for (final (tableName, rowId) in dead) {
      final row = (await OcptRawRowOps.read(
        database: database,
        table: tables[tableName]!,
        rowId: rowId,
      ))!;
      final keys = await database.customSelect('PRAGMA foreign_key_list("$tableName")').get();
      for (final key in keys) {
        final column = key.read<String>('from');
        final parentTable = key.read<String>('table');
        final parent = tables[parentTable];
        final value = row[column];
        if (parent == null || value == null || !ocptIsOwnershipReference(tableName, column)) {
          continue;
        }
        final to = key.readNullable<String>('to') ?? 'id';
        final parentRow = await database
            .customSelect(
              'SELECT is_deleted, id FROM "$parentTable" WHERE "$to" = ?',
              variables: [Variable<Object>(value)],
            )
            .getSingleOrNull();
        if (parentRow != null &&
            parentRow.data['is_deleted'] == 1 &&
            !dead.contains((parentTable, parentRow.data['id'].toString()))) {
          isLiftable = false;
        }
      }
    }

    return isLiftable ? dead : null;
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
