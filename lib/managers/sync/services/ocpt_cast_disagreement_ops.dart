// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_ids.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

/// What a merge says of a role whose retained candidate is not the person it is cast with.
///
/// Retaining a candidate writes the candidacy and the cast of the role in one transaction, and
/// turns down the other leads it knows. Two people who retain different candidates apart each
/// leave a consistent state, and the per-column merge of the two leaves two retained candidacies
/// and one cast. Nothing is rewritten for them (`docs/adr/0038`): the disagreement is told once in
/// the journal, on the cast of the role, and a person decides who plays the part.
abstract final class OcptCastDisagreementOps {
  /// The device name the journal entries are attributed to: they are the merge's, not a person's.
  static const _engineDeviceId = 'cast-disagreement';

  /// Write a journal entry for every live retained candidacy of a role whose person is not the one
  /// the role is cast with, when the role has retained candidacies whose status two devices
  /// stamped, and answer how many rows it wrote. Each entry has an id derived from the stamp that
  /// retained the candidacy, so two replicas that find it write one row and a later disagreement
  /// is told again.
  static Future<int> record({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
  }) async {
    // The retained candidacies of each role, with the stamp of their status: what two people
    // who retained apart wrote.
    final retained = await database
        .customSelect(
          'SELECT c.id AS candidate_id, c.role_id AS role_id, c.person_id AS person_id, '
          'r.person_id AS cast_id, v.device_id AS device_id, v.version AS version '
          'FROM role_candidates c JOIN roles r ON r.id = c.role_id '
          'JOIN row_field_versions v ON v.table_name = ? AND v.row_id = c.id '
          "AND v.column_name = 'status' AND v.version > 0 "
          "WHERE c.is_deleted = 0 AND r.is_deleted = 0 AND c.status = 'retained' "
          'AND c.person_id NOT IN (SELECT person_id FROM person_erasures) '
          'ORDER BY c.role_id, c.id',
          variables: [const Variable<String>('role_candidates')],
        )
        .get();
    final byRole = <String, List<QueryRow>>{};
    for (final row in retained) {
      byRole.putIfAbsent(row.read<String>('role_id'), () => []).add(row);
    }
    // Two retained candidacies of one role, made by two devices: a recast by hand, a role merge
    // or a first merge of rows nobody stamped is no disagreement.
    final rows = [
      for (final group in byRole.values)
        if (group.length > 1 &&
            group.map((row) => row.read<String>('device_id')).toSet().length > 1)
          ...group.where(
            (row) => row.readNullable<String>('cast_id') != row.read<String>('person_id'),
          ),
    ];
    var written = 0;
    for (final row in rows) {
      final id = ocptFieldConflictId(
        tableName: 'roles',
        rowId: row.read<String>('role_id'),
        columnName: 'personId',
        loserDeviceId: row.read<String>('device_id'),
        loserVersion: row.read<int>('version'),
        discriminator: row.read<String>('candidate_id'),
      );
      final existing = await (database.select(
        database.ocptSyncConflictsTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (existing != null) {
        continue;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptSyncConflictsTable,
        rowId: id,
        current: null,
        next: OcptSyncConflictRow(
          id: id,
          kind: OcptSyncConflictKind.fieldJournal,
          targetTableName: 'roles',
          rowId: row.read<String>('role_id'),
          columnName: 'personId',
          screenplayId: '',
          revisionId: '',
          stepId: '',
          startLine: 0,
          baseText: '',
          winnerText: ocptEncodeFieldValue(row.readNullable<String>('cast_id')),
          loserText: ocptEncodeFieldValue(row.read<String>('person_id')),
          contextBefore: '',
          contextAfter: '',
          winnerDeviceId: _engineDeviceId,
          winnerVersion: 0,
          loserDeviceId: _engineDeviceId,
          loserVersion: 0,
          isFromRestore: false,
          detectedAt: DateTime.now().toUtc(),
          isDeleted: false,
        ),
        stamps: stamps,
      );
      written++;
    }

    return written;
  }
}
