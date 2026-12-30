// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Run schema version 8's own `onUpgrade` step, called from [OcptProjectDatabase.migration] for a
/// file opened below it:
///
/// - creates the synchronised `milestones`, the dates that hold the project (in the version
///   payload);
/// - creates the synchronised `tasks`, what is left to do and by when (in the version payload);
/// - creates the synchronised `task_assignees`, who takes a task on, one row per person (in the
///   version payload);
/// - rewrites every calendar day the file holds to the form that names it in every time zone
///   (`docs/adr/0048-a-day-is-stored-as-the-day-it-names.md`): a day was written as the writer's
///   local midnight with its offset, whose first ten characters are the day they meant.
///
/// The tables are additive (`docs/adr/0007-schema-migration-policy.md`) and start empty. The days
/// are rewritten without a stamp: every replica makes the same text of the same row, so there is
/// nothing to push and nothing to conflict about.
Future<void> ocptMigrateToSchemaV8({
  required Migrator migrator,
  required OcptProjectDatabase database,
}) async {
  await migrator.createTable(database.ocptMilestonesTable);
  await migrator.createTable(database.ocptTasksTable);
  await migrator.createTable(database.ocptTaskAssigneesTable);
  await _rewriteDays(database);
}

/// The day columns a file below version 8 holds, by table.
///
/// Spelt here rather than read from `ocptDayColumns`: a migration step is about the file as it was
/// at this version, and a later day column does not exist when it runs.
const _dayColumns = {
  'assets': ['valid_from', 'valid_until'],
  'budget_allowances': ['date', 'end_date'],
  'budget_commitments': ['due_date'],
  'budget_entries': ['date'],
  'budget_revenues': ['date'],
  'elements': ['return_date'],
  'location_availabilities': ['start_date', 'end_date'],
  'locations': ['permit_date'],
  'people': ['birth_date', 'image_rights_date'],
  'person_unavailabilities': ['start_date', 'end_date'],
  'role_candidates': ['auditioned_on'],
  'shooting_days': ['date'],
};

/// Keep the first ten characters of every day of [_dayColumns], its writer's day, as midnight UTC.
/// A text that does not start with a day is left as it is.
Future<void> _rewriteDays(OcptProjectDatabase database) async {
  for (final MapEntry(key: table, value: columns) in _dayColumns.entries) {
    for (final column in columns) {
      await database.customStatement(
        'UPDATE "$table" SET "$column" = substr("$column", 1, 10) || \'T00:00:00.000Z\' '
        'WHERE "$column" GLOB \'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*\'',
      );
    }
  }
}
