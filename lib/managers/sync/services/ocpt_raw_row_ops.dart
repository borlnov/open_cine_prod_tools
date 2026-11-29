// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';

/// Read and write one row of any synchronised table as the raw SQL cell values it holds, keyed by
/// SQL column name: what the conflict engine needs over tables it only knows as a [TableInfo].
class OcptRawRowOps {
  /// Class constructor
  const OcptRawRowOps._();

  /// Get the SQL expression naming [table]'s row key, which `row_field_versions.rowId` spells.
  static String _keyExpression(TableInfo<Table, Object?> table) =>
      ocptCompositeRowStampKeySqlExpression(
        table.$primaryKey.map((column) => '"${column.name}"').toList(),
      );

  /// Get the row [rowId] of [table], tombstone included, or null when this replica has none.
  static Future<Map<String, Object?>?> read({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required String rowId,
  }) async {
    final row = await database
        .customSelect(
          'SELECT * FROM "${table.actualTableName}" WHERE ${_keyExpression(table)} = ?',
          variables: [Variable<String>(rowId)],
          readsFrom: {table},
        )
        .getSingleOrNull();

    return row?.data;
  }

  /// Set [values] (raw SQL cell values by SQL column name) on the row [rowId] of [table].
  static Future<void> write({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required String rowId,
    required Map<String, Object?> values,
  }) async {
    if (values.isEmpty) {
      return;
    }

    await database.customUpdate(
      'UPDATE "${table.actualTableName}" SET '
      '${values.keys.map((name) => '"$name" = ?').join(', ')} '
      'WHERE ${_keyExpression(table)} = ?',
      variables: [
        for (final value in values.values) Variable<Object>(value),
        Variable<String>(rowId),
      ],
      updates: {table},
    );
  }
}
