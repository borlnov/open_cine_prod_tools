// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_kind.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';

/// The ways a day of 2 March 2026 is found written: by writers east and west of this machine, in
/// UTC, with no zone, and alone.
const _writtenForms = [
  '2026-03-02T00:00:00.000 +14:00',
  '2026-03-02T00:00:00.000 +01:00',
  '2026-03-02T00:00:00.000 -05:00',
  '2026-03-02T00:00:00.000 -11:00',
  '2026-03-02T00:00:00.000Z',
  '2026-03-02T00:00:00.000',
  '2026-03-02',
];

/// The columns of the schema that hold an instant: when something was done, whatever the day.
const _instantColumns = {
  'active_shots.set_at',
  'asset_blob_transfers.last_attempt_at',
  'asset_blob_transfers.uploaded_at',
  'assets.added_at',
  'dismissed_alerts.dismissed_at',
  'local_erasures.erased_at',
  'media_loads.mounted_at',
  'media_loads.offloaded_at',
  'on_set_notes.created_at',
  'person_erasures.erased_at',
  'project_info.created_at',
  'project_versions.created_at',
  'screenplay_revisions.created_at',
  'screenplay_snapshots.created_at',
  'screenplays.updated_at',
  'sync_conflict_decisions.decided_at',
  'sync_conflicts.detected_at',
  'sync_parked_changesets.parked_at',
  'take_tags.created_at',
  'takes.recorded_at',
};

/// Tell whether [column] is stored as a calendar day: the only columns holding a `DateTime` through
/// a converter, nullable ones included, since a converter of `DateTime` is one of a nullable
/// `DateTime` too.
bool _holdsADay(GeneratedColumn<Object> column) =>
    column is GeneratedColumnWithTypeConverter &&
    column.converter is TypeConverter<DateTime?, String?>;

/// Run the tests of the calendar days the project database stores.
void main() {
  late OcptProjectDatabase database;

  setUp(() => database = OcptProjectDatabase.memory());
  tearDown(() => database.close());

  Future<void> insertRawDay(String id, String text) =>
      database.customStatement('INSERT INTO shooting_days (id, date) VALUES (?, ?)', [id, text]);

  for (final form in _writtenForms) {
    test('a day written as "$form" reads as that day here', () async {
      await insertRawDay('day', form);

      final row = await database.select(database.ocptShootingDaysTable).getSingle();

      expect(row.date, DateTime(2026, 3, 2));
    });
  }

  test('a day is written the same way whatever zone or time of day it is given in', () async {
    for (final (id, date) in [
      ('local', DateTime(2026, 3, 2, 23, 59)),
      ('midnight', DateTime(2026, 3, 2)),
      ('utc', DateTime.utc(2026, 3, 2, 14, 30)),
    ]) {
      await database
          .into(database.ocptShootingDaysTable)
          .insert(OcptShootingDaysTableCompanion.insert(id: id, date: date));
    }

    final rows = await database.customSelect('SELECT date FROM shooting_days').get();

    expect([
      for (final row in rows) row.read<String>('date'),
    ], List.filled(3, '2026-03-02T00:00:00.000Z'));
  });

  test('a text that is no date is refused, as before', () async {
    await insertRawDay('day', 'not a date');

    expect(database.select(database.ocptShootingDaysTable).get(), throwsFormatException);
  });

  test('every date column of the schema is listed as a day or as an instant', () {
    final days = <String>{};
    final instants = <String>{};
    for (final table in database.allTables) {
      for (final column in table.$columns) {
        final name = '${table.actualTableName}.${column.name}';
        if (_holdsADay(column)) {
          days.add(name);
        } else if (column.type == DriftSqlType.dateTime) {
          instants.add(name);
        }
      }
    }

    expect(days, ocptDayColumns, reason: 'a new day column is listed in ocptDayColumns');
    expect(instants, _instantColumns, reason: 'a new date column chooses: a day or an instant');
  });

  test('every day column is shown to a person as a date, and no other column is', () {
    final shownAsDates = {
      for (final table in database.allTables)
        for (final column in table.$columns)
          if (ocptFieldValueSpecOf(table.actualTableName, ocptDartFieldName(column.name)).kind ==
              OcptFieldValueKind.date)
            '${table.actualTableName}.${column.name}',
    };

    expect(shownAsDates, ocptDayColumns);
  });
}
