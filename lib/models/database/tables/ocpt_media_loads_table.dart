// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_media_cards_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_recording_devices_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_days_table.dart';

/// A reel of a recording device: one pass of a medium through the device, between two formats.
/// Schema version 7's addition.
///
/// The reel carries the number written in the names of the files a camera records ("A003"), and
/// is what a laboratory offloads. Its [id] is **deterministic** (`ocptDeterministicLinkId` over the
/// table, the device and the label), so two devices of the crew that each open reel "A004" of the
/// same camera write the same row.
///
/// [cardId] names the physical card the reel sits on (`media_cards`), when the crew tracks its
/// cards. The columns about the offload ([offloadedAt], [offloadedBy], [backupCount]) are written
/// when the crew notes the offload of a card, and stay empty otherwise; a reel that is offloaded is
/// no longer the reel in progress of its device.
@DataClassName('OcptMediaLoadRow')
class OcptMediaLoadsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptMediaLoadsTable}
  @override
  String get tableName => 'media_loads';

  /// Get the deterministic, unique id of this reel — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get the device this reel is a reel of.
  TextColumn get deviceId => text().references(OcptRecordingDevicesTable, #id)();

  /// Get the label of this reel, as the files of its device carry it: "A003".
  TextColumn get label => text().withDefault(const Constant(''))();

  /// Get the id of the physical card this reel sits on, or null when the crew does not track cards.
  TextColumn get cardId => text().nullable().references(OcptMediaCardsTable, #id)();

  /// Get the shooting day of the first take of this reel, or null when it is not known.
  TextColumn get shootingDayId => text().nullable().references(OcptShootingDaysTable, #id)();

  /// Get when the medium entered the device.
  DateTimeColumn get mountedAt => dateTime()();

  /// Get when the reel was offloaded, or null while it was not.
  DateTimeColumn get offloadedAt => dateTime().nullable()();

  /// Get who offloaded the reel.
  TextColumn get offloadedBy => text().withDefault(const Constant(''))();

  /// Get how many copies of the reel were made.
  IntColumn get backupCount => integer().withDefault(const Constant(0))();

  /// Get a free remark about the reel.
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
