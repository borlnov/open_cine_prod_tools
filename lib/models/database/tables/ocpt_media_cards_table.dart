// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_recording_device_kind_converter.dart';

/// A physical card the crew holds in hand, the one it labels, offloads, backs up and reuses:
/// schema version 7's addition.
///
/// A card's [id] is **deterministic** (`ocptDeterministicLinkId` over the table, its kind and its
/// ordinal among the cards of that kind): two devices of the crew that each declare "the first
/// camera card" write the same row, and the per-column merge settles what each typed. A card is
/// told apart from a reel (`media_loads`), which is the number written in the names of the files
/// and is never reused: a card is reused, and holds one reel after another.
///
/// A card **stores no state**. Where it is, whether it is to be offloaded and whether it may be
/// reused are all read from its latest reel (`ocptMediaCardStateOf`).
@DataClassName('OcptMediaCardRow')
class OcptMediaCardsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptMediaCardsTable}
  @override
  String get tableName => 'media_cards';

  /// Get the deterministic, unique id of this card — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get what this card is the medium of: a camera or a sound recorder, as the devices are.
  TextColumn get kind => text().map(const OcptRecordingDeviceKindConverter())();

  /// Get the label stuck on the card: "Carte 2".
  TextColumn get label => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
