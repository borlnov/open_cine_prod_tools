// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';

/// Read and write one row of any synchronised table as the raw SQL cell values it holds, keyed by
/// SQL column name: what the conflict engine needs over tables it only knows as a [TableInfo].
class OcptRawRowOps {
  /// The number of ids a statement reading many rows names at most.
  static const _readChunkSize = 500;

  /// The name of the column [readMany] adds to tell which row of its answer is which.
  static const _rowKeyAlias = '__ocpt_row_key';

  /// Class constructor
  const OcptRawRowOps._();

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

  /// Get the rows [rowIds] of [table], tombstones included, by row id: a row this replica does not
  /// hold is absent. They are read in as few queries as the number of variables a statement takes
  /// allows, rather than one by one.
  static Future<Map<String, Map<String, Object?>>> readMany({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required Iterable<String> rowIds,
  }) async {
    final ids = rowIds.toSet().toList();
    final rows = <String, Map<String, Object?>>{};
    for (var start = 0; start < ids.length; start += _readChunkSize) {
      final chunk = ids.sublist(start, math.min(start + _readChunkSize, ids.length));
      final found = await database
          .customSelect(
            'SELECT *, ${_keyExpression(table)} AS "$_rowKeyAlias" '
            'FROM "${table.actualTableName}" '
            'WHERE ${_keyExpression(table)} IN (${List.filled(chunk.length, '?').join(', ')})',
            variables: [for (final id in chunk) Variable<String>(id)],
            readsFrom: {table},
          )
          .get();
      for (final row in found) {
        final data = {...row.data}..remove(_rowKeyAlias);
        rows['${row.data[_rowKeyAlias]}'] = data;
      }
    }

    return rows;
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

  /// Get the SQL expression naming [table]'s row key, which `row_field_versions.rowId` spells.
  static String _keyExpression(TableInfo<Table, Object?> table) =>
      ocptCompositeRowStampKeySqlExpression(
        table.$primaryKey.map((column) => '"${column.name}"').toList(),
      );
}
