// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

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

  /// Write a journal entry for every live retained candidacy whose person is not the one the role
  /// is cast with, and answer how many rows it wrote. Each entry has an id derived from the
  /// candidacy, so two replicas that find it write one row.
  static Future<int> record({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
  }) async {
    final rows = await database
        .customSelect(
          'SELECT c.id AS candidate_id, c.role_id AS role_id, c.person_id AS person_id, '
          'r.person_id AS cast_id FROM role_candidates c JOIN roles r ON r.id = c.role_id '
          "WHERE c.is_deleted = 0 AND r.is_deleted = 0 AND c.status = 'retained' "
          'AND (r.person_id IS NULL OR r.person_id <> c.person_id) '
          'AND c.person_id NOT IN (SELECT person_id FROM person_erasures) '
          'ORDER BY c.id',
        )
        .get();
    var written = 0;
    for (final row in rows) {
      final id = ocptFieldConflictId(
        tableName: 'roles',
        rowId: row.read<String>('role_id'),
        columnName: 'personId',
        loserDeviceId: _engineDeviceId,
        loserVersion: 0,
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
