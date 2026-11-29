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
///
/// - `screenplays.fountain_text`, the working text of a screenplay: what the replicas exchange of
///   it is its revisions (`screenplay_revisions`), merged on receipt, so two replicas never
///   overwrite one another's text column by column. A row received from another replica starts
///   with the empty text, which the merge of its revisions fills.
///
/// - `sync_conflicts.status`, whether the conflict is still open: it mirrors the resolution record
///   (`resolution_record`, the one synchronised column of a decision), which the merge resolves
///   itself, and every replica derives it again from the record.
const ocptSynchronisedLocalColumns = <String, Map<String, Object>>{
  'scenes': {'char_start': 0, 'char_end': 0},
  'screenplays': {'fountain_text': ''},
  'sync_conflicts': {'status': 'open'},
};

/// The tables that keep an `is_deleted` column and are nevertheless **local to each replica**, by
/// SQL name: `screenplay_snapshots`, the safety copies a replica takes of its own text. Pruning
/// them past their cap still marks a row instead of removing it, which is why the column stays,
/// but nothing stamps, pushes or merges them: [ocptSynchronisedTables] leaves them out, and a
/// changeset an older build wrote that names one of them is ignored for that table.
const ocptLocalTombstonedTables = {'screenplay_snapshots'};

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
/// `project_versions`, `local_erasures`, `sync_relay_cursors`, `sync_parked_changesets` and
/// `screenplay_sync_heads` all lack it today — and a future
/// synchronised table is swept in the moment its own migration adds that column, with nothing here
/// to update for it.
Iterable<TableInfo<Table, Object?>> ocptSynchronisedTables(OcptProjectDatabase database) =>
    database.allTables.where(
      (table) =>
          !ocptLocalTombstonedTables.contains(table.actualTableName) &&
          table.$columns.any((column) => column.name == _ocptTombstoneColumnSqlName),
    );

/// The SQL names of the tables whose rows a replica rewrites when it merges or derives a
/// screenplay's text: what a mode reloads on once a changeset touched a screenplay.
const ocptDerivedTableNames = {
  'screenplays',
  'scenes',
  'roles',
  'role_episodes',
  'shot_characters',
  'shot_coverages',
  'shots',
  'breakdown_tags',
  'scene_breakdowns',
  'scene_elements',
  'scene_sets',
  'shooting_day_blocks',
};
