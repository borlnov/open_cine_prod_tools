// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_ownership_references.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';

/// A row of a synchronised table: the SQL name of the table and the key a stamp names the row by.
typedef OcptOwnedRowKey = (String table, String id);

/// One foreign key a row cannot live without (`ocptOwnershipReferences`).
typedef _OwnershipKey = ({String child, String column, String parent, String to});

/// How many ids one statement names at most.
const _chunkSize = 400;

/// How many owners a chain is climbed through before it is taken for a cycle.
const _maxClimb = 16;

/// Walk the ownership of the rows of a project, in both directions, with a few keyed queries a
/// table and a level and never one a row: the deleted owners a row hangs from, through live rows
/// too, and the topmost of a chain of deleted rows.
///
/// What the detection of work done inside something another person deleted reads.
class OcptOwnershipWalker {
  /// The project file.
  final OcptProjectDatabase database;

  /// The synchronised tables, by SQL name.
  final Map<String, TableInfo<Table, Object?>> tablesByName;

  /// Every ownership foreign key of the synchronised tables, read once.
  List<_OwnershipKey>? _keys;

  /// Class constructor
  OcptOwnershipWalker({required this.database, required this.tablesByName});

  /// Get, among the rows [ids] of [table], those that belong directly to a deleted row, each with
  /// the deleted owners (the table and the id of each).
  Future<Map<String, List<OcptOwnedRowKey>>> deletedOwnersOf(
    String table,
    Iterable<String> ids,
  ) async {
    final found = <String, List<OcptOwnedRowKey>>{};
    final idList = ids.toList();
    for (final key in (await _ownershipKeys()).where((key) => key.child == table)) {
      for (var start = 0; start < idList.length; start += _chunkSize) {
        final chunk = idList.sublist(
          start,
          start + _chunkSize > idList.length ? idList.length : start + _chunkSize,
        );
        final rows = await database
            .customSelect(
              'SELECT ${_keyExpression(table, 'c')} AS child, p."id" AS owner '
              'FROM "$table" c JOIN "${key.parent}" p ON c."${key.column}" = p."${key.to}" '
              'WHERE p.is_deleted = 1 '
              'AND ${_keyExpression(table, 'c')} '
              'IN (${List.filled(chunk.length, '?').join(', ')})',
              variables: [for (final id in chunk) Variable<String>(id)],
            )
            .get();
        for (final row in rows) {
          found.putIfAbsent(row.read<String>('child'), () => []).add((
            key.parent,
            row.read<String>('owner'),
          ));
        }
      }
    }

    return found;
  }

  /// Get the topmost deleted owner above the deleted row [owner]: the highest row of the chain of
  /// deleted rows it belongs to, [owner] itself when none of its own owners is deleted. When a row
  /// belongs to several deleted owners, the lowest key is the one followed, the same on every
  /// replica.
  Future<OcptOwnedRowKey> topmostDeleted(OcptOwnedRowKey owner) async {
    var current = owner;
    for (var depth = 0; depth < _maxClimb; depth++) {
      final above = await deletedOwnersOf(current.$1, [current.$2]);
      final owners = [...?above[current.$2]]..sort(_compare);
      if (owners.isEmpty) {
        break;
      }
      current = owners.first;
    }

    return current;
  }

  /// Get, for each of the live [rows], the deleted rows it hangs from: every owner that is deleted,
  /// reached directly or through live rows, climbing every path with one query a table and a
  /// level, whatever the number of rows and of deleted rows in the project.
  ///
  /// A path stops at the first deleted row it meets: the topmost of the chain above is
  /// [topmostDeleted]'s to find. A row that hangs from no deleted row has no entry.
  Future<Map<OcptOwnedRowKey, Set<OcptOwnedRowKey>>> deletedOwnersAbove(
    Iterable<OcptOwnedRowKey> rows,
  ) async {
    final keys = await _ownershipKeys();
    final found = <OcptOwnedRowKey, Set<OcptOwnedRowKey>>{};
    // The rows each climbed row stands for: the work rows whose path goes through it.
    var frontier = <OcptOwnedRowKey, Set<OcptOwnedRowKey>>{
      for (final row in rows) row: {row},
    };
    var isFirstLevel = true;
    for (var depth = 0; depth < _maxClimb && frontier.isNotEmpty; depth++) {
      final next = <OcptOwnedRowKey, Set<OcptOwnedRowKey>>{};
      final byTable = <String, List<String>>{};
      for (final (table, id) in frontier.keys) {
        byTable.putIfAbsent(table, () => []).add(id);
      }
      for (final MapEntry(key: table, value: ids) in byTable.entries) {
        for (final key in keys.where((key) => key.child == table)) {
          for (var start = 0; start < ids.length; start += _chunkSize) {
            final chunk = ids.sublist(
              start,
              start + _chunkSize > ids.length ? ids.length : start + _chunkSize,
            );
            final result = await database
                .customSelect(
                  'SELECT ${_keyExpression(table, 'c')} AS child, p."id" AS owner, '
                  'p.is_deleted AS dead FROM "$table" c JOIN "${key.parent}" p '
                  'ON c."${key.column}" = p."${key.to}" '
                  '${isFirstLevel ? 'WHERE c.is_deleted = 0 AND ' : 'WHERE '}'
                  '${_keyExpression(table, 'c')} IN (${List.filled(chunk.length, '?').join(', ')})',
                  variables: [for (final id in chunk) Variable<String>(id)],
                )
                .get();
            for (final row in result) {
              final owner = (key.parent, row.read<String>('owner'));
              final origins = frontier[(table, row.read<String>('child'))]!;
              if (row.read<int>('dead') == 1) {
                for (final origin in origins) {
                  found.putIfAbsent(origin, () => {}).add(owner);
                }
              } else {
                next.putIfAbsent(owner, () => {}).addAll(origins);
              }
            }
          }
        }
      }
      frontier = next;
      isFirstLevel = false;
    }

    return found;
  }

  /// Get the SQL expression that names a row of [table] the way a stamp does.
  String _keyExpression(String table, String alias) => ocptCompositeRowStampKeySqlExpression([
    for (final column in tablesByName[table]!.$primaryKey) '$alias."${column.name}"',
  ]);

  /// Get every ownership foreign key, with the table it names.
  Future<List<_OwnershipKey>> _ownershipKeys() async {
    final known = _keys;
    if (known != null) {
      return known;
    }

    final keys = <_OwnershipKey>[];
    for (final table in tablesByName.keys) {
      final owned = ocptOwnershipReferences[table];
      if (owned == null) {
        continue;
      }
      for (final key in await database.customSelect('PRAGMA foreign_key_list("$table")').get()) {
        final column = key.read<String>('from');
        final parent = key.read<String>('table');
        if (owned.contains(column) && tablesByName.containsKey(parent) && parent != table) {
          keys.add((
            child: table,
            column: column,
            parent: parent,
            to: key.readNullable<String>('to') ?? 'id',
          ));
        }
      }
    }

    return _keys = keys;
  }

  /// Compare two row keys, by table then by id.
  static int _compare(OcptOwnedRowKey first, OcptOwnedRowKey second) {
    final byTable = first.$1.compareTo(second.$1);

    return byTable != 0 ? byTable : first.$2.compareTo(second.$2);
  }
}
