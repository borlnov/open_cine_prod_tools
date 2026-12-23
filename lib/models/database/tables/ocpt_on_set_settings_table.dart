// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// The choices of the crew about how the on-set mode works, one row for the whole project: schema
/// version 7's addition.
///
/// It is synchronised, and not a row of `project_info` (which is local to each replica), because
/// the choice is the crew's: the script supervisor's device must know that the camera department
/// tracks its cards. The row's [id] is **deterministic** (`ocptDeterministicLinkId` over the table
/// alone), so two devices that each turn an option on write the same row.
@DataClassName('OcptOnSetSettingsRow')
class OcptOnSetSettingsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptOnSetSettingsTable}
  @override
  String get tableName => 'on_set_settings';

  /// Get the deterministic, unique id of the one row — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get whether the crew notes the offload of its cards in the application, off by default.
  BoolColumn get tracksMediaOffload => boolean().withDefault(const Constant(false))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
