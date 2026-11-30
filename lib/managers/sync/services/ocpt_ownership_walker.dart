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
/// table and never one a row: the rows that hang from a deleted owner, and the rows that hang
/// from a given one, transitively.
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
  /// the deleted owners (the table and the id of each); only the live ones when [onlyLiveChildren].
  Future<Map<String, List<OcptOwnedRowKey>>> deletedOwnersOf(
    String table,
    Iterable<String> ids, {
    bool onlyLiveChildren = false,
  }) async {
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
              'WHERE p.is_deleted = 1 ${onlyLiveChildren ? 'AND c.is_deleted = 0 ' : ''}'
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

  /// Get the live rows that belong, directly or through other live rows, to one of the rows
  /// [roots] (a table and an id each), the roots themselves left out.
  Future<Set<OcptOwnedRowKey>> liveRowsOwnedBy(Iterable<OcptOwnedRowKey> roots) async {
    final keys = await _ownershipKeys();
    final found = <OcptOwnedRowKey>{};
    var frontier = roots.toSet();
    for (var depth = 0; depth < _maxClimb && frontier.isNotEmpty; depth++) {
      final next = <OcptOwnedRowKey>{};
      final byTable = <String, List<String>>{};
      for (final (table, id) in frontier) {
        byTable.putIfAbsent(table, () => []).add(id);
      }
      for (final MapEntry(key: parent, value: ids) in byTable.entries) {
        for (final key in keys.where((key) => key.parent == parent)) {
          // The foreign key names the parent by `to`, which is its id but for a few tables: the
          // roots are named by id, so a key onto another column is read through the parent.
          for (var start = 0; start < ids.length; start += _chunkSize) {
            final chunk = ids.sublist(
              start,
              start + _chunkSize > ids.length ? ids.length : start + _chunkSize,
            );
            final rows = await database
                .customSelect(
                  'SELECT ${_keyExpression(key.child, 'c')} AS child FROM "${key.child}" c '
                  'JOIN "$parent" p ON c."${key.column}" = p."${key.to}" '
                  'WHERE c.is_deleted = 0 AND p."id" IN '
                  '(${List.filled(chunk.length, '?').join(', ')})',
                  variables: [for (final id in chunk) Variable<String>(id)],
                )
                .get();
            for (final row in rows) {
              final child = (key.child, row.read<String>('child'));
              if (!roots.contains(child) && found.add(child)) {
                next.add(child);
              }
            }
          }
        }
      }
      frontier = next;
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
