// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_object_place_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';

/// How many objects a place climbs through at most: a chain longer than that is a cycle.
const _maxDepth = 8;

/// Read where objects of the synchronised tables stand (see [OcptObjectPlace]): the objects they
/// belong to, named by what the rows hold and with no word of the interface.
///
/// A row is read whether it is deleted or not, and a parent that is missing ends the climb: a
/// place is always answered, as far as the rows go. One instance reads one project once: it keeps
/// what it read, and is dropped with the read it served.
class OcptObjectPlaceOps {
  /// The project read.
  final OcptProjectDatabase _database;

  /// The synchronised tables of the project, by SQL name.
  final Map<String, TableInfo<Table, Object?>> _tables;

  /// The rows already read, by place key; null for a row this replica does not hold.
  final Map<String, Map<String, Object?>?> _rows = {};

  /// The places already built, by place key.
  final Map<String, OcptObjectPlace> _places = {};

  /// The ids each ranking query answered, by the query and its variables, so that the many shots
  /// of one scene are ranked by one read.
  final Map<String, List<String>> _ranks = {};

  /// Whether the project holds several episodes, so that a place names the episode.
  final bool _hasSeveralEpisodes;

  /// Class constructor
  OcptObjectPlaceOps._(this._database, this._tables, this._hasSeveralEpisodes);

  /// Get the place of the object [rowId] of [tableName].
  Future<OcptObjectPlace> _place(String tableName, String rowId, int depth) async {
    final key = ocptPlaceKey(tableName, rowId);
    final known = _places[key];
    if (known != null) {
      return known;
    }

    final steps = <OcptPlaceStep>[];
    final row = await _row(tableName, rowId);
    final spec = ocptPlaceSpecOf(tableName);
    if (row != null && spec != null && depth < _maxDepth) {
      for (final (column, table) in spec.parents) {
        final parentId = row[column];
        if (parentId is String && parentId.isNotEmpty) {
          final parent = await _place(table, parentId, depth + 1);
          steps.addAll(
            parent.steps.where((step) => _hasSeveralEpisodes || step.tableName != 'screenplays'),
          );
          break;
        }
      }
      if (steps.isEmpty) {
        for (final (parentTable, column) in spec.reverseParents) {
          final parentId = await _pointingAt(parentTable, column, rowId);
          if (parentId != null) {
            final parent = await _place(parentTable, parentId, depth + 1);
            steps.addAll(
              parent.steps.where((step) => _hasSeveralEpisodes || step.tableName != 'screenplays'),
            );
            break;
          }
        }
      }
    }
    steps.add(await _step(tableName, rowId, row, spec, depth));

    return _places[key] = OcptObjectPlace(tableName: tableName, rowId: rowId, steps: steps);
  }

  /// Get the id of the row of [tableName] whose [column] is [rowId], a live one first, or null
  /// when there is none.
  Future<String?> _pointingAt(String tableName, String column, String rowId) async {
    final rows = await _database
        .customSelect(
          'SELECT id FROM "$tableName" WHERE "$column" = ? ORDER BY is_deleted, id LIMIT 1',
          variables: [Variable<String>(rowId)],
        )
        .get();

    return rows.isEmpty ? null : rows.first.read<String>('id');
  }

  /// Get the step of the object [rowId] of [tableName], whose row is [row] (null when missing).
  Future<OcptPlaceStep> _step(
    String tableName,
    String rowId,
    Map<String, Object?>? row,
    OcptPlaceSpec? spec,
    int depth,
  ) async {
    if (row == null || spec == null) {
      return OcptPlaceStep(tableName: tableName, rowId: rowId, isMissing: row == null);
    }

    var text = '';
    var number = -1;
    switch (spec.naming) {
      case OcptPlaceNaming.columns:
        text = _firstText(row, spec.textColumns);
      case OcptPlaceNaming.sceneNumber:
        text = await _sceneNumber(row);
      case OcptPlaceNaming.shotCode:
        text = await _shotCode(row, rowId);
      case OcptPlaceNaming.dayRank:
        number = await _rank(
          'SELECT id FROM "shooting_days" WHERE is_deleted = 0 ORDER BY date, sort_key, id',
          [],
          rowId,
        );
      case OcptPlaceNaming.siblingRank:
        final (column, _) = spec.parents.first;
        number = await _rank(
          'SELECT id FROM "$tableName" WHERE is_deleted = 0 AND "$column" = ? '
          'ORDER BY sort_key, id',
          [Variable<Object>(row[column])],
          rowId,
        );
      case OcptPlaceNaming.personName:
        text = [
          for (final column in const ['first_name', 'last_name'])
            if ('${row[column] ?? ''}'.trim().isNotEmpty) '${row[column]}'.trim(),
        ].join(' ');
      case OcptPlaceNaming.codeAndLabel:
        text = [
          for (final column in const ['code', 'label'])
            if ('${row[column] ?? ''}'.trim().isNotEmpty) '${row[column]}'.trim(),
        ].join(' ');
    }

    final nameFrom = spec.nameFrom;
    if (text.isEmpty && nameFrom != null && depth < _maxDepth) {
      final reference = row[nameFrom.$1];
      if (reference is String && reference.isNotEmpty) {
        text = (await _place(nameFrom.$2, reference, depth + 1)).object.text;
      }
    }
    if (tableName == 'shooting_day_blocks' && row['anchor_minute'] is int) {
      number = row['anchor_minute']! as int;
    }

    return OcptPlaceStep(
      tableName: tableName,
      rowId: rowId,
      text: text,
      number: number,
      isDeleted: row['is_deleted'] == 1,
    );
  }

  /// Get the number the scene [row] goes by.
  Future<String> _sceneNumber(Map<String, Object?> row) async {
    final own = '${row['scene_number'] ?? ''}'.trim();
    if (own.isNotEmpty) {
      return own;
    }
    final position = row['position'];

    return position is int ? '${position + 1}' : '';
  }

  /// Get the code of the shot [row], its scene's number and its rank among the shots of its own
  /// series in the scene: the image shots (`2/3`) or the planned sound-only takes (`2/S1`).
  Future<String> _shotCode(Map<String, Object?> row, String rowId) async {
    final sceneId = row['scene_id'];
    if (sceneId is! String || sceneId.isEmpty) {
      return '';
    }
    final scene = await _row('scenes', sceneId);
    final isSoundOnly = row['sound_only_kind'] != null;
    final rank = await _rank(
      'SELECT id FROM "shots" WHERE is_deleted = 0 AND scene_id = ? AND '
      '${isSoundOnly ? 'sound_only_kind IS NOT NULL' : 'sound_only_kind IS NULL'} '
      'ORDER BY sort_key, id',
      [Variable<String>(sceneId)],
      rowId,
    );

    return scene == null || rank < 0
        ? ''
        : '${await _sceneNumber(scene)}/${isSoundOnly ? 'S' : ''}${rank + 1}';
  }

  /// Get the rank, from zero, of [rowId] among the ids [sql] selects, or -1 when it is not one.
  Future<int> _rank(String sql, List<Variable<Object>> variables, String rowId) async {
    final key = '$sql|${variables.map((variable) => variable.value).join('|')}';
    var ids = _ranks[key];
    if (ids == null) {
      final rows = await _database.customSelect(sql, variables: variables).get();
      ids = _ranks[key] = [for (final row in rows) row.read<String>('id')];
    }

    return ids.indexOf(rowId);
  }

  /// Read, a table at a time, the rows of [keys] and of the objects they belong to or are named
  /// after, so that building the places asks the database for none of them one by one.
  Future<void> _prefetch(Iterable<(String, String)> keys) async {
    var pending = keys.toSet();
    for (var depth = 0; depth < _maxDepth && pending.isNotEmpty; depth++) {
      final idsByTable = <String, Set<String>>{};
      for (final (tableName, rowId) in pending) {
        if (!_rows.containsKey(ocptPlaceKey(tableName, rowId))) {
          idsByTable.putIfAbsent(tableName, () => {}).add(rowId);
        }
      }

      final next = <(String, String)>{};
      for (final entry in idsByTable.entries) {
        final table = _tables[entry.key];
        final found = table == null
            ? const <String, Map<String, Object?>>{}
            : await OcptRawRowOps.readMany(database: _database, table: table, rowIds: entry.value);
        final spec = ocptPlaceSpecOf(entry.key);
        for (final rowId in entry.value) {
          final row = found[rowId];
          _rows[ocptPlaceKey(entry.key, rowId)] = row;
          if (row == null || spec == null) {
            continue;
          }

          for (final (column, parentTable) in spec.parents) {
            final parentId = row[column];
            if (parentId is String && parentId.isNotEmpty) {
              next.add((parentTable, parentId));
              break;
            }
          }
          final nameFrom = spec.nameFrom;
          final reference = nameFrom == null ? null : row[nameFrom.$1];
          if (nameFrom != null && reference is String && reference.isNotEmpty) {
            next.add((nameFrom.$2, reference));
          }
        }
      }
      pending = next;
    }
  }

  /// Get the first of the [columns] of [row] that is not blank.
  String _firstText(Map<String, Object?> row, List<String> columns) {
    for (final column in columns) {
      final value = '${row[column] ?? ''}'.trim();
      if (value.isNotEmpty) {
        return value;
      }
    }

    return '';
  }

  /// Get the row [rowId] of [tableName], or null when this replica has none.
  Future<Map<String, Object?>?> _row(String tableName, String rowId) async {
    final key = ocptPlaceKey(tableName, rowId);
    if (_rows.containsKey(key)) {
      return _rows[key];
    }
    final table = _tables[tableName];
    final row = table == null
        ? null
        : await OcptRawRowOps.read(database: _database, table: table, rowId: rowId);

    return _rows[key] = row;
  }

  /// Read the places of [keys] (`(table, row)` pairs) in [database], by [ocptPlaceKey].
  static Future<Map<String, OcptObjectPlace>> load({
    required OcptProjectDatabase database,
    required Iterable<(String, String)> keys,
  }) async {
    final live =
        await (database.selectOnly(database.ocptScreenplaysTable)
              ..addColumns([database.ocptScreenplaysTable.id])
              ..where(database.ocptScreenplaysTable.isDeleted.not()))
            .get();
    final reader = OcptObjectPlaceOps._(database, {
      for (final table in ocptSynchronisedTables(database)) table.actualTableName: table,
    }, live.length > 1);

    await reader._prefetch(keys);

    return {
      for (final (table, row) in keys.toSet())
        ocptPlaceKey(table, row): await reader._place(table, row, 0),
    };
  }
}
