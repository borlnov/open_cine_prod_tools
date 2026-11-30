// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_ids.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_person_links.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

/// Tell, in the conflicts and the journal, a value a write replaces without its author having
/// seen it: the one place a write of this replica records what it sets aside.
///
/// It lives with the row stamping, which both a plain save with a base and the decision about a
/// conflict call, and which the sync layer already depends on. The conflict row has the id
/// `ocptFieldConflictId` derives from the stamp that is replaced, so two replicas that record the
/// same replacement write one row.
class OcptReplacedValueRecorder {
  /// Tell whether [rowId] of [tableName] (a [row] of the SQL columns' Dart spelling) is about a
  /// person erased, or only owned by one: nothing is recorded about their rows.
  static Future<bool> isAboutErasedPerson({
    required OcptProjectDatabase database,
    required String tableName,
    required String rowId,
    required Map<String, Object?> row,
  }) async {
    final erased = {
      for (final erasure
          in await database.customSelect('SELECT person_id FROM person_erasures').get())
        erasure.read<String>('person_id'),
    };
    if (erased.isEmpty) {
      return false;
    }

    final ownerColumn = ocptPersonOwnedColumns[tableName];

    return (tableName == 'people' && erased.contains(rowId)) ||
        (ownerColumn != null && erased.contains(row[ocptDartFieldName(ownerColumn)]));
  }

  /// Tell, for the column [column] (Dart spelling) of the row [rowId] of [tableName], that this
  /// write sets [replaced] aside for [value]: an open conflict for a long text, an entry of the
  /// journal for a short value, nothing for a column the policy ignores or one already told.
  ///
  /// Answers whether a row was written.
  static Future<bool> record({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String tableName,
    required String rowId,
    required String column,
    required Object? replaced,
    required Object? value,
    DateTime? now,
  }) async {
    final policy = ocptConflictPolicyOf(tableName, column);
    if (policy == OcptConflictFieldPolicy.ignored || column == 'isDeleted') {
      return false;
    }

    final stamp =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (stamp) =>
                  stamp.targetTableName.equals(tableName) &
                  stamp.rowId.equals(rowId) &
                  stamp.columnName.equals(column),
            ))
            .getSingleOrNull();
    final id = ocptFieldConflictId(
      tableName: tableName,
      rowId: rowId,
      columnName: column,
      loserDeviceId: stamp?.deviceId ?? '',
      loserVersion: stamp?.version ?? 0,
    );
    final existing = await (database.select(
      database.ocptSyncConflictsTable,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    if (existing != null) {
      return false;
    }

    final isLong = policy == OcptConflictFieldPolicy.longText;
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptSyncConflictsTable,
      rowId: id,
      current: null,
      next: OcptSyncConflictRow(
        id: id,
        kind: isLong ? OcptSyncConflictKind.fieldOverwritten : OcptSyncConflictKind.fieldJournal,
        targetTableName: tableName,
        rowId: rowId,
        columnName: column,
        screenplayId: '',
        revisionId: '',
        stepId: '',
        startLine: 0,
        baseText: '',
        winnerText: ocptEncodeFieldValue(value),
        loserText: ocptEncodeFieldValue(replaced),
        contextBefore: '',
        contextAfter: '',
        winnerDeviceId: stamps.deviceId,
        winnerVersion: stamps.version,
        loserDeviceId: stamp?.deviceId ?? '',
        loserVersion: stamp?.version ?? 0,
        isFromRestore: false,
        detectedAt: (now ?? DateTime.now()).toUtc(),
        isDeleted: false,
      ),
      stamps: stamps,
    );

    return true;
  }
}
