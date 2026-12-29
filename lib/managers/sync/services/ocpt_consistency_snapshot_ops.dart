// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_snapshot.dart';

/// The tables the rules of consistency read, and the one that holds the dismissals: a change of
/// any of their rows is a change of the alerts.
const _readTables = [
  'people',
  'locations',
  'sets',
  'elements',
  'roles',
  'budget_entries',
  'budget_commitments',
  'budget_lines',
  'person_unavailabilities',
  'location_availabilities',
  'budget_allowances',
  'tasks',
  'dismissed_alerts',
];

/// Read from a project the rows `ocptComputeConsistencyAlerts` judges, with one keyed or aggregate
/// query per rule and none per row, and the fingerprint those rows are told apart by.
abstract final class OcptConsistencySnapshotOps {
  /// Tell whether [database] holds a project that is paired with a relay right now. Nothing is
  /// alerted about a project that is not: a single person made every row of it.
  static Future<bool> isPaired(OcptProjectDatabase database) async =>
      (await database.customSelect('SELECT 1 FROM sync_pairings LIMIT 1').get()).isNotEmpty;

  /// Get a text that changes whenever a row the rules read does: the number of stamps of the
  /// tables they read, their sum and their highest version. A stamp that a merge or a write
  /// replaces always grows, so the sum moves; a row that is added adds stamps. Aggregates over the
  /// stamps of a few tables, not a read of the rows.
  static Future<String> fingerprint(OcptProjectDatabase database) async {
    final stamps = await database
        .customSelect(
          'SELECT COUNT(*) AS n, COALESCE(SUM(version), 0) AS total, '
          'COALESCE(MAX(version), 0) AS highest FROM row_field_versions '
          'WHERE table_name IN (${List.filled(_readTables.length, '?').join(', ')})',
          variables: [for (final table in _readTables) Variable<String>(table)],
        )
        .getSingle();

    return '${stamps.read<int>('n')}:${stamps.read<int>('total')}:${stamps.read<int>('highest')}';
  }

  /// Read the snapshot of [database].
  static Future<OcptConsistencySnapshot> load(OcptProjectDatabase database) async {
    final people = await _read(database, 'people', {
      'firstName': 'first_name',
      'lastName': 'last_name',
      'email': 'email',
      'phone': 'phone',
    });
    final locations = await _read(database, 'locations', {'name': 'name', 'city': 'city'});
    final sets = await _read(database, 'sets', {'locationId': 'location_id', 'name': 'name'});
    final elements = await _read(database, 'elements', {'category': 'category', 'name': 'name'});
    final roles = await _read(database, 'roles', {'name': 'name', 'origin': 'is_from_screenplay'});

    return OcptConsistencySnapshot(
      people: people,
      locations: locations,
      sets: sets,
      elements: elements,
      roles: roles,
      entries: await _read(
        database,
        'budget_entries',
        {'debit': 'debit_cents', 'credit': 'credit_cents'},
        where: 'debit_cents <> 0 AND credit_cents <> 0',
        withCreators: false,
      ),
      windows: await _windows(database),
      commitments: await _commitments(database),
    );
  }

  /// Get the device that first wrote each row of [table]: the one whose stamp of the `id` column
  /// the row came with. A row nobody stamped, or a table with no `id` column, has none.
  static Future<Map<String, String>> _creators(OcptProjectDatabase database, String table) async {
    final rows = await database
        .customSelect(
          'SELECT row_id, device_id FROM row_field_versions '
          "WHERE table_name = ? AND column_name = 'id'",
          variables: [Variable<String>(table)],
        )
        .get();

    return {for (final row in rows) row.read<String>('row_id'): row.read<String>('device_id')};
  }

  /// Read the live rows of [table], with the SQL [columns] by field name.
  static Future<List<OcptAlertRow>> _read(
    OcptProjectDatabase database,
    String table,
    Map<String, String> columns, {
    String where = '1 = 1',
    bool withCreators = true,
  }) async {
    final creators = withCreators ? await _creators(database, table) : const <String, String>{};
    final rows = await database
        .customSelect(
          'SELECT id, ${columns.values.map((column) => '"$column"').join(', ')} '
          'FROM "$table" WHERE is_deleted = 0 AND ($where)',
        )
        .get();

    return [
      for (final row in rows)
        (
          row: (table, row.read<String>('id')),
          creatorDeviceId: creators[row.read<String>('id')] ?? '',
          fields: {
            for (final entry in columns.entries) entry.key: '${row.data[entry.value] ?? ''}',
          },
        ),
    ];
  }

  /// Read the live rows that hold a window that ends before it starts.
  ///
  /// The dates are stored as text, and compared and reported by their day alone (`yyyy-MM-dd`):
  /// two devices may write the same day with different time zone suffixes, and both must key the
  /// one alert alike.
  static Future<List<OcptAlertRow>> _windows(OcptProjectDatabase database) async {
    final windows = <OcptAlertRow>[];
    for (final (table, start, end) in const [
      ('person_unavailabilities', 'start_date', 'end_date'),
      ('location_availabilities', 'start_date', 'end_date'),
      ('budget_allowances', 'date', 'end_date'),
      ('tasks', 'start_date', 'deadline'),
    ]) {
      final rows = await database
          .customSelect(
            'SELECT id, substr("$start", 1, 10) AS start_value, '
            'substr("$end", 1, 10) AS end_value FROM "$table" '
            'WHERE is_deleted = 0 AND "$start" IS NOT NULL AND "$end" IS NOT NULL '
            'AND substr("$end", 1, 10) < substr("$start", 1, 10)',
          )
          .get();
      for (final row in rows) {
        windows.add((
          row: (table, row.read<String>('id')),
          creatorDeviceId: '',
          fields: {'start': row.read<String>('start_value'), 'end': row.read<String>('end_value')},
        ));
      }
    }

    return windows;
  }

  /// Read the live commitments whose line belongs to another poste.
  static Future<List<OcptAlertRow>> _commitments(OcptProjectDatabase database) async {
    final rows = await database
        .customSelect(
          'SELECT c.id AS id, c.line_id AS line_id, c.poste_id AS poste_id, '
          'l.poste_id AS line_poste_id FROM budget_commitments c '
          'JOIN budget_lines l ON l.id = c.line_id WHERE c.is_deleted = 0 AND l.is_deleted = 0 '
          'AND l.poste_id <> c.poste_id',
        )
        .get();

    return [
      for (final row in rows)
        (
          row: ('budget_commitments', row.read<String>('id')),
          creatorDeviceId: '',
          fields: {
            'lineId': row.read<String>('line_id'),
            'posteId': row.read<String>('poste_id'),
            'linePosteId': row.read<String>('line_poste_id'),
          },
        ),
    ];
  }
}
