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
///   version payload).
///
/// Additive (`docs/adr/0007-schema-migration-policy.md`): the three tables start empty and no row
/// of any other table is touched.
Future<void> ocptMigrateToSchemaV8({
  required Migrator migrator,
  required OcptProjectDatabase database,
}) async {
  await migrator.createTable(database.ocptMilestonesTable);
  await migrator.createTable(database.ocptTasksTable);
  await migrator.createTable(database.ocptTaskAssigneesTable);
}
