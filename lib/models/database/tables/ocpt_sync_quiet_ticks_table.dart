// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// The versions this replica stamped without a person editing: schema version 6's addition.
///
/// A write the engine makes for itself (what a merge derives from a text, a conflict row, a scrub)
/// and the writes of a project version restore are stamped like any other, so that they converge.
/// Concurrency detection must not read them as someone's edit though: an engine write never raises
/// anything, and a restore is told in the journal and never as a card. Each of those writes shares
/// one version (a transaction has one tick), recorded here with what it was. The ticks a changeset
/// carries travel in its payload, so the replica that receives them tells them apart as well.
///
/// **This table is local and is never synchronised**: it carries no `isDeleted` and no stamp, and
/// is part of neither `OcptProjectVersionPayload` nor `OcptProjectVersionCodec.contentDigest`.
@DataClassName('OcptSyncQuietTickRow')
class OcptSyncQuietTicksTable extends Table {
  /// {@macro open_cine_prod_tools.OcptSyncQuietTicksTable}
  @override
  String get tableName => 'sync_quiet_ticks';

  /// Get the device whose stamps the row speaks of: a file copied from another replica carries
  /// that replica's ticks, which are of no use to this one.
  TextColumn get deviceId => text()();

  /// Get the version of the device's stamps the row speaks of.
  IntColumn get version => integer()();

  /// Get what the writes of that version were, by the name of an `OcptQuietTickKind`.
  TextColumn get kind => text()();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {deviceId, version};
}
