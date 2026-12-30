// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// The columns of the project database holding a calendar day rather than an instant, as
/// `table.sql_column`.
///
/// Every other date column is an instant (`ocpt_day_columns_test` makes a new one choose).
const ocptDayColumns = <String>{
  'assets.valid_from',
  'assets.valid_until',
  'budget_allowances.date',
  'budget_allowances.end_date',
  'budget_commitments.due_date',
  'budget_entries.date',
  'budget_revenues.date',
  'elements.return_date',
  'location_availabilities.end_date',
  'location_availabilities.start_date',
  'locations.permit_date',
  'milestones.date',
  'people.birth_date',
  'people.image_rights_date',
  'person_unavailabilities.end_date',
  'person_unavailabilities.start_date',
  'role_candidates.auditioned_on',
  'shooting_days.date',
  'tasks.deadline',
  'tasks.start_date',
};

/// The shape of a stored date: a day, alone or followed by a time.
final _ocptDayPrefix = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:$|[T ])');

/// Get the calendar day the stored [text] names, at local midnight, or null when it does not start
/// with a day.
///
/// The day is the one the writer meant, its first ten characters, whatever zone follows: a day is
/// not an instant, and reading it through its offset would move it (ADR 0048).
DateTime? ocptDayOfStoredText(String text) {
  final match = _ocptDayPrefix.firstMatch(text);

  return match == null
      ? null
      : DateTime(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
        );
}

/// Get the calendar day [text] names, at local midnight: as [ocptDayOfStoredText], and for any
/// other date form the day its instant falls on here. Throws a [FormatException] when [text] is no
/// date.
DateTime ocptReadStoredDay(String text) =>
    ocptDayOfStoredText(text) ?? ocptDayOf(DateTime.parse(text).toLocal());

/// Get the text the calendar day of [day] is stored as, the same in every time zone: its year,
/// month and day at midnight UTC, whatever its time of day.
///
/// The `Z` is what an earlier build needs to read the day it names.
String ocptStoredTextOfDay(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day).toIso8601String();

/// Tell whether the column named [dartColumnName] of the table [tableName] holds a calendar day.
bool ocptIsDayColumn(String tableName, String dartColumnName) => ocptDayColumns.any(
  (column) =>
      column.startsWith('$tableName.') &&
      ocptDartFieldName(column.substring(tableName.length + 1)) == dartColumnName,
);

/// Get the raw SQL [value] of the column [dartColumnName] of [tableName] in the form this build
/// stores it: a day written with a zone becomes the same day in the canonical form, and any other
/// value is returned as it is.
Object? ocptCanonicalRawValue(String tableName, String dartColumnName, Object? value) {
  if (value is! String || !ocptIsDayColumn(tableName, dartColumnName)) {
    return value;
  }

  final day = ocptDayOfStoredText(value);

  return day == null ? value : ocptStoredTextOfDay(day);
}
