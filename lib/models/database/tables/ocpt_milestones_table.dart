// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_day_converter.dart';

/// A date that holds the whole project: schema version 8's addition.
///
/// The tasks to be done before it name it through `tasks.milestone_id`. A milestone belongs to the
/// project and to no episode, and its place in a list comes from its [date], so it carries no
/// `sortKey`.
@DataClassName('OcptMilestoneRow')
class OcptMilestonesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptMilestonesTable}
  @override
  String get tableName => 'milestones';

  /// Get the stable, unique id of this milestone (a UUID).
  TextColumn get id => text()();

  /// Get the name of this milestone, as typed.
  TextColumn get name => text().withDefault(const Constant(''))();

  /// Get the calendar day this milestone falls on.
  TextColumn get date => text().map(const OcptDayConverter())();

  /// Get what this milestone is about, free multi-line text.
  TextColumn get description => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
