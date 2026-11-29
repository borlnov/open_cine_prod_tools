// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// The name each device of a shared project goes by: schema version 6's addition, so the people
/// who share a project can tell who did what when two of them touched the same place.
///
/// One row per device, keyed by the device id every stamp already carries, written by that device
/// alone when a session starts and whenever its person changes the name (stored once per app, in
/// the settings, and copied into the table of every project the device shares). The row is
/// **synchronised**, so every replica reads the name of every other: the conflict cards, the
/// presence avatars and the resolution history look names up here by device id, and fall back to
/// the presence label when a device has none.
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**: it records
/// who a device is, which is sync state and not what the user edits, and a restore must not
/// tombstone the name another replica still goes by.
@DataClassName('OcptSyncDeviceRow')
class OcptSyncDevicesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptSyncDevicesTable}
  @override
  String get tableName => 'sync_devices';

  /// Get the id of the device: the one its stamps and its presence frames carry.
  TextColumn get deviceId => text()();

  /// Get the name the person gave the device, such as "Julie" or "Tablette régie".
  TextColumn get displayName => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {deviceId};
}
