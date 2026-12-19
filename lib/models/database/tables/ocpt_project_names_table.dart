// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// The name a person gave the project after creating it, one row for the whole project: schema
/// version 7's addition. The table holds no row until the first rename.
///
/// It is synchronised, and not a column of `project_info` (which is local to each replica),
/// because the name is the team's: a rename made on one device has to reach the others. The row's
/// [id] is **deterministic** (`ocptDeterministicLinkId` over the table alone), so two devices that
/// each rename the project write the same row and the later write wins.
///
/// **The name the project was created with stays in `project_info.name`, and is never rewritten:**
/// the effective name of a project is this row's [name] when it is live and not blank, and
/// `project_info.name` otherwise (`OcptProjectNameService`).
///
/// **Out of the version payload, the content digest and the restore.** The name says which project
/// this is, not what it holds: a version never carried it, and restoring an old version must not
/// rename the project for the whole team, the way it does not move the shot being shot
/// (`active_shots`).
@DataClassName('OcptProjectNameRow')
class OcptProjectNamesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptProjectNamesTable}
  @override
  String get tableName => 'project_names';

  /// Get the deterministic, unique id of the one row — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get the name of the project, as typed (trimmed).
  TextColumn get name => text()();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
