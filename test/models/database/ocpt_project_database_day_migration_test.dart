// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'ocpt_project_database_ddl_fixtures.dart';

/// Run the tests of the calendar days the version 8 migration step rewrites.
void main() {
  test(
    'the v7 to v8 step rewrites every calendar day of a file to the form that names it',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('ocpt_migration_v7_days_test_');
      addTearDown(() => tempDir.delete(recursive: true));
      final filePath = p.join(tempDir.path, 'movie.ocpt');
      // Writers east and west of this machine, as far as they go, in UTC and with no zone.
      const forms = [
        '2026-03-02T00:00:00.000 +14:00',
        '2026-03-02T00:00:00.000 +01:00',
        '2026-03-02T00:00:00.000 -11:00',
        '2026-03-02T00:00:00.000Z',
        '2026-03-02T00:00:00.000',
      ];
      // The day columns a 0.7.0 file holds: `milestones` and `tasks` come with v8.
      final columns = [
        for (final column in ocptDayColumns)
          if (!column.startsWith('milestones.') && !column.startsWith('tasks.')) column,
      ]..sort();
      const instant = '2026-03-02T23:30:00.000 +14:00';

      final raw = sqlite3.open(filePath);
      for (final statement in v7Ddl) {
        raw.execute(statement);
      }
      final rowsByTable = <String, List<String>>{};
      for (final column in columns) {
        final parts = column.split('.');
        rowsByTable.putIfAbsent(parts.first, () => []).add(parts.last);
      }
      for (final MapEntry(key: table, value: days) in rowsByTable.entries) {
        final needed = [
          for (final info in raw.select('PRAGMA table_info($table)'))
            if (info['notnull'] == 1 && info['dflt_value'] == null && !days.contains(info['name']))
              (info['name'] as String, info['type'] as String),
        ];
        for (var index = 0; index < forms.length; index++) {
          final names = [for (final (name, _) in needed) name, ...days];
          raw.execute(
            'INSERT INTO $table (${names.join(', ')}) VALUES (${names.map((_) => '?').join(', ')})',
            [
              for (final (name, type) in needed)
                if (name == 'added_at') instant else if (type == 'TEXT') '$name$index' else index,
              for (final _ in days) forms[index],
            ],
          );
        }
      }
      raw
        ..execute('PRAGMA user_version = 7')
        ..dispose();

      final migrated = OcptProjectDatabase(File(filePath));
      addTearDown(migrated.close);

      for (final MapEntry(key: table, value: days) in rowsByTable.entries) {
        for (final day in days) {
          final rows = await migrated.customSelect('SELECT $day AS day FROM $table').get();
          expect(
            [for (final row in rows) row.read<String>('day')],
            List.filled(forms.length, '2026-03-02T00:00:00.000Z'),
            reason: '$table.$day',
          );
        }
      }
      final added = await migrated.customSelect('SELECT added_at FROM assets').get();
      expect(added.first.read<String>('added_at'), instant, reason: 'an instant is left alone');
      expect(
        await migrated.select(migrated.ocptRowFieldVersionsTable).get(),
        isEmpty,
        reason: 'every replica does the same, so nothing is stamped',
      );
    },
  );

  test('the v7 to v8 step leaves a day that is null or unreadable as it is', () async {
    final tempDir = await Directory.systemTemp.createTemp('ocpt_migration_v7_bad_day_test_');
    addTearDown(() => tempDir.delete(recursive: true));
    final filePath = p.join(tempDir.path, 'movie.ocpt');
    final raw = sqlite3.open(filePath);
    for (final statement in v7Ddl) {
      raw.execute(statement);
    }
    raw
      ..execute("INSERT INTO shooting_days (id, date) VALUES ('day', 'soon')")
      ..execute("INSERT INTO people (id) VALUES ('person')")
      ..execute('PRAGMA user_version = 7')
      ..dispose();

    final migrated = OcptProjectDatabase(File(filePath));
    addTearDown(migrated.close);

    final day = await migrated.customSelect('SELECT date FROM shooting_days').getSingle();
    expect(day.read<String>('date'), 'soon');
    final person = await migrated.select(migrated.ocptPeopleTable).getSingle();
    expect(person.birthDate, isNull);
  });
}
