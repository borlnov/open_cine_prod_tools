// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_day_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_task_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_milestones_table.dart';

/// Something left to do for the production, between a start and a deadline: schema version 8's
/// addition.
///
/// Who takes it on is one `task_assignees` row per person. A task belongs to the project and to no
/// episode, and its place in a list comes from its dates, so it carries no `sortKey`.
///
/// [milestoneId] may name a milestone that has been deleted: the task keeps the reference and is
/// read as one with no milestone, so that the milestone brought back finds its tasks again.
@DataClassName('OcptTaskRow')
class OcptTasksTable extends Table {
  /// {@macro open_cine_prod_tools.OcptTasksTable}
  @override
  String get tableName => 'tasks';

  /// Get the stable, unique id of this task (a UUID).
  TextColumn get id => text()();

  /// Get the title of this task, as typed.
  TextColumn get title => text().withDefault(const Constant(''))();

  /// Get what this task is about, free multi-line text.
  TextColumn get description => text().withDefault(const Constant(''))();

  /// Get the calendar day this task starts on.
  TextColumn get startDate => text().map(const OcptDayConverter())();

  /// Get the calendar day this task has to be finished by.
  TextColumn get deadline => text().map(const OcptDayConverter())();

  /// Get where this task stands.
  // The stored literal below must match `OcptTaskStatus.toDo.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get status =>
      text().map(const OcptTaskStatusConverter()).withDefault(const Constant('toDo'))();

  /// Get the milestone this task is to be done before, or null when it has none.
  TextColumn get milestoneId => text().nullable().references(OcptMilestonesTable, #id)();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
