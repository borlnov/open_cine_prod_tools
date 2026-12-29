// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';

/// The writing of one table of a version's payload back, shared by the parts of a restore.
abstract final class OcptProjectVersionsTableRestoreOps {
  /// Restore one table of a payload: [payloadRows] are written over whatever [table] currently
  /// holds in [database], and whatever it holds beyond them is tombstoned.
  ///
  /// The three cases, each stamped through [stamps] unless the table is one no merge ever sees:
  ///
  /// - a row the payload holds and the working copy doesn't is **inserted**, and every one of its
  ///   columns stamped;
  /// - a row both hold is **updated**, and only the columns whose value actually changes are
  ///   stamped. A column that already matches the payload is left alone: that is what keeps a
  ///   restore from stomping an unrelated concurrent edit that happened to agree with it;
  /// - a row the working copy holds and the payload doesn't is **tombstoned**, never deleted, and
  ///   its tombstone column stamped. One already tombstoned is left untouched, stamp included.
  ///
  /// [rowIdOf] names a row both in the map matching the two sides up and in
  /// `row_field_versions.rowId`, so a composite primary key goes through
  /// [ocptCompositeRowStampKey]. [tombstonedOf] returns the row as its own tombstone — returning it
  /// unchanged is how a table with no tombstone column would opt out.
  ///
  /// The per-row write and stamp itself — insert, update or tombstone-in-place alike — is
  /// [OcptRowStampService.writeAndStamp]: the machinery shared with whatever, later, writes an
  /// ordinary domain-service edit into `row_field_versions` the same way.
  static Future<void> restoreTable<D extends DataClass>({
    required OcptProjectDatabase database,
    required TableInfo<Table, D> table,
    required List<D> payloadRows,
    required String Function(D row) rowIdOf,
    required D Function(D row) tombstonedOf,
    required OcptRowStampService? stamps,
  }) async {
    final leftovers = {for (final row in await database.select(table).get()) rowIdOf(row): row};

    for (final row in payloadRows) {
      final rowId = rowIdOf(row);
      final current = leftovers.remove(rowId);

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: table,
        rowId: rowId,
        current: current,
        next: row,
        stamps: stamps,
      );
    }

    for (final leftover in leftovers.entries) {
      final tombstone = tombstonedOf(leftover.value);
      if (tombstone == leftover.value) {
        continue;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: table,
        rowId: leftover.key,
        current: leftover.value,
        next: tombstone,
        stamps: stamps,
      );
    }
  }
}
