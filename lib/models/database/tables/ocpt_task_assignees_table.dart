// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_people_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_tasks_table.dart';

/// One person taking a task on: schema version 8's addition.
///
/// One row per task and person, rather than a column of the task, so that two devices adding
/// somebody each keep both. Its [id] is **deterministic** (`ocptDeterministicLinkId` over the
/// table, the task and the person): two devices that put the same person on the same task write the
/// same row, and putting them back after taking them off revives it.
///
/// The row is **owned by the person**: erasing them tombstones it, like every row of
/// `ocptPersonOwnedColumns`.
@DataClassName('OcptTaskAssigneeRow')
class OcptTaskAssigneesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptTaskAssigneesTable}
  @override
  String get tableName => 'task_assignees';

  /// Get the deterministic, unique id of this assignment, see the class doc comment.
  TextColumn get id => text()();

  /// Get the task taken on.
  TextColumn get taskId => text().references(OcptTasksTable, #id)();

  /// Get the person taking it on.
  TextColumn get personId => text().references(OcptPeopleTable, #id)();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
