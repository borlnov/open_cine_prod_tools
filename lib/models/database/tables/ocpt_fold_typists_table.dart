// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// Who typed what the engine wrote when it folded two scenes: schema version 6's addition.
///
/// A fold merges the notes and the status of two breakdowns, or the quantity and the notes of two
/// element links, and stamps the result as its own, which hides whose text it is. Before it
/// overwrites a column, the fold records here the device that wrote the stamp it replaces, under
/// the stamp it writes, so that the conflict this replica tells about that column names the person
/// who typed the text (and not the replica that happened to run the fold).
///
/// **This table is local and is never synchronised**: it carries no `isDeleted` and no stamp, and
/// is part of neither `OcptProjectVersionPayload` nor `OcptProjectVersionCodec.contentDigest`.
@DataClassName('OcptFoldTypistRow')
class OcptFoldTypistsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptFoldTypistsTable}
  @override
  String get tableName => 'fold_typists';

  /// Get the device that wrote the engine stamp the row speaks of: this replica.
  TextColumn get deviceId => text()();

  /// Get the version of that engine stamp.
  IntColumn get version => integer()();

  /// Get the SQL name of the table of the row the stamp is on.
  TextColumn get targetTableName => text()();

  /// Get the id of the row the stamp is on.
  TextColumn get rowId => text()();

  /// Get the column, spelt as a stamp spells it.
  TextColumn get columnName => text()();

  /// Get the device that wrote the stamp the engine's replaced: who typed the text.
  TextColumn get typistDeviceId => text()();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {deviceId, version, targetTableName, rowId, columnName};
}
