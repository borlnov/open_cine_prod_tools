// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// Which writes of each other device this replica has applied: schema version 6's addition, the
/// half of concurrency detection a Lamport clock cannot give (`docs/architecture/sync.md`).
///
/// A clock says that a write made in knowledge of another has a higher version; it cannot say that
/// a higher version was made in knowledge of it. Every changeset carries the pushing device's own
/// view of this table, so whoever receives it can tell whether the writer had **seen** a given
/// write of its own before pushing.
///
/// A row says, for one device, which of its versions are known: the versions up to [prefix] (every
/// write of the device at or below it has been applied), and the ranges of [ranges] beyond it,
/// each `lo:hi` meaning the versions above `lo` up to `hi`. A single "highest version seen" cannot
/// say it soundly: a changeset of a device applied through one relay while an earlier one waits
/// parked, or on another relay, would make this replica claim knowledge of writes it never
/// applied. A range is only added in the transaction that applies the changeset covering it.
///
/// **This table is local and is never synchronised**, on the exact model of
/// `OcptSyncRelayCursorsTable`: it describes what this replica has received, so it carries no
/// `isDeleted` and no stamp, and is part of neither `OcptProjectVersionPayload` nor
/// `OcptProjectVersionCodec.contentDigest`.
@DataClassName('OcptSyncDeviceKnowledgeRow')
class OcptSyncDeviceKnowledgeTable extends Table {
  /// {@macro open_cine_prod_tools.OcptSyncDeviceKnowledgeTable}
  @override
  String get tableName => 'sync_device_knowledge';

  /// Get the id of the device whose writes this row accounts for.
  TextColumn get deviceId => text()();

  /// Get the version up to which every write of the device is known.
  IntColumn get prefix => integer().withDefault(const Constant(0))();

  /// Get the ranges of known versions beyond [prefix], as `lo:hi` pairs joined with commas, in
  /// ascending order and disjoint.
  TextColumn get ranges => text().withDefault(const Constant(''))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {deviceId};
}
