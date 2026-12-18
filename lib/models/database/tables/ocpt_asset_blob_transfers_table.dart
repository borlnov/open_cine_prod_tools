// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// Where the transfer of the files of owned assets stands on this replica: schema version 7's
/// addition, for the photos the crew shares through a relay.
///
/// One row per **digest** (the SHA-256 of a file, which is also the id of its blob on a relay): the
/// image and the thumbnail of a photo are two digests, and two photos of the same bytes are one.
/// [uploadedAt] says this replica knows the relay holds the blob (it sent it, or it listed it, or
/// it fetched it from there); the attempts and the failure are what the last try of a transfer
/// left, so that a screen can say why a file is not there yet. A file already on this device has no
/// need of a row: "downloaded" is the presence of the file, which a row would only duplicate.
///
/// **This table is local and is never synchronised**: it carries no `isDeleted` and no stamp, and
/// is part of neither `OcptProjectVersionPayload` nor `OcptProjectVersionCodec.contentDigest`. It
/// describes this replica's own relationship to a relay, as a delivery cursor does
/// (`OcptSyncRelayCursorsTable`), so another replica can disagree with every row of it and a
/// version restore must leave it alone.
@DataClassName('OcptAssetBlobTransferRow')
class OcptAssetBlobTransfersTable extends Table {
  /// {@macro open_cine_prod_tools.OcptAssetBlobTransfersTable}
  @override
  String get tableName => 'asset_blob_transfers';

  /// Get the SHA-256 of the file, as lowercase hex: its identity on this device and on the relay.
  TextColumn get digest => text()();

  /// Get when this replica last learnt that the relay holds the blob, or null when it does not
  /// know it does.
  DateTimeColumn get uploadedAt => dateTime().nullable()();

  /// Get when a transfer of the blob was last tried, or null before the first try.
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();

  /// Get how many tries have failed since the blob last moved, which is reset by a success.
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// Get why the last try failed, by the name of an `OcptAssetTransferFailure`, or null when it did
  /// not.
  TextColumn get failure => text().nullable()();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {digest};
}
