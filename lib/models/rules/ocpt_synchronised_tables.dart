// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// The SQL name of the tombstone column `docs/adr/0010-sync-ready-data-model-prerequisites.md`
/// puts on every synchronised table — the one column [ocptSynchronisedTables] tests for.
const _ocptTombstoneColumnSqlName = 'is_deleted';

/// The columns of a synchronised table that stay **local to each replica**, keyed by the table's
/// SQL
/// name, each with the value a row received from another replica starts with.
///
/// A local column is never stamped in `row_field_versions`, so it is never pushed and never
/// merged: an incoming stamp naming it is ignored, and an existing row keeps its own value. They
/// are the columns whose value is derived from state a replica holds on its own and recomputes
/// after every change, which would otherwise be rewritten (and re-sent) for every row that follows
/// a keystroke:
///
/// - `scenes.char_start` and `scenes.char_end`, the character range of a scene in the screenplay
///   text — each replica recomputes them from its own text (`OcptSceneIndexService.reconcile`),
///   and `0` is what a scene row starts with until that recomputation runs, at the end of the
///   transaction that received it.
const ocptSynchronisedLocalColumns = <String, Map<String, Object>>{
  'scenes': {'char_start': 0, 'char_end': 0},
};

/// Tell whether the column [dartFieldName] — the Dart spelling of its SQL name, as a stamp carries
/// it — of the synchronised table [tableName] is one of [ocptSynchronisedLocalColumns].
bool ocptIsLocalColumn(String tableName, String dartFieldName) {
  final localColumns = ocptSynchronisedLocalColumns[tableName];

  return localColumns != null &&
      localColumns.keys.any((sqlName) => ocptDartFieldName(sqlName) == dartFieldName);
}

/// Get every table of [database] the changeset engine may generate a changeset from, or apply one
/// to:
/// every [TableInfo] carrying the tombstone column ADR 0010 puts on a synchronised table.
///
/// This is a **rule**, not a maintained list: a table with no `is_deleted` column drops out on its
/// own for being local rather than synchronised — `project_info`, `row_field_versions`,
/// `project_versions`, `local_erasures`, `sync_relay_cursors` and `sync_parked_changesets` all lack
/// it today — and a future
/// synchronised table is swept in the moment its own migration adds that column, with nothing here
/// to update for it.
Iterable<TableInfo<Table, Object?>> ocptSynchronisedTables(OcptProjectDatabase database) => database
    .allTables
    .where((table) => table.$columns.any((column) => column.name == _ocptTombstoneColumnSqlName));
