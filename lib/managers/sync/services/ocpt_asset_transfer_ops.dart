// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_owned_asset_files.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_failure.dart';

/// The reads and writes of the transfer of the files of owned assets: the assets that have files to
/// move, and the local `asset_blob_transfers` table saying where each blob stands.
///
/// Static, since it holds nothing: `OcptAssetTransferService` and `OcptAssetTransferReader` both
/// read through it.
abstract final class OcptAssetTransferOps {
  /// Load the files of every live asset that has one the app owns beside the project (a relative
  /// path) and a digest for it, in the order of their ids.
  static Future<List<OcptOwnedAssetFiles>> loadOwnedFiles(OcptProjectDatabase database) async {
    final rows =
        await (database.select(database.ocptAssetsTable)
              ..where((table) => table.isDeleted.equals(false) & table.contentDigest.isNotNull())
              ..orderBy([(table) => OrderingTerm.asc(table.id)]))
            .get();

    return [
      for (final row in rows)
        if (ocptIsOwnedAssetPath(row.path))
          OcptOwnedAssetFiles(
            assetId: row.id,
            kind: row.kind,
            imagePath: row.path,
            thumbnailPath: ocptOwnedImageThumbnailPathOf(row.path),
            imageDigest: row.contentDigest!,
            thumbnailDigest: row.thumbnailDigest,
          ),
    ];
  }

  /// Load the files of the live asset [assetId], or null when it has none to move.
  static Future<OcptOwnedAssetFiles?> loadOwnedFilesOf(
    OcptProjectDatabase database,
    String assetId,
  ) async {
    final all = await loadOwnedFiles(database);

    return all.where((files) => files.assetId == assetId).firstOrNull;
  }

  /// Load every row of `asset_blob_transfers`, by digest.
  static Future<Map<String, OcptAssetBlobTransferRow>> loadRecords(
    OcptProjectDatabase database,
  ) async => {
    for (final row in await database.select(database.ocptAssetBlobTransfersTable).get())
      row.digest: row,
  };

  /// Record that the relay holds the blob [digest] as of [now]: a success wipes what the failures
  /// before it said.
  static Future<void> recordOnRelay(OcptProjectDatabase database, String digest, DateTime now) =>
      _upsert(
        database,
        digest,
        (current) => OcptAssetBlobTransferRow(
          digest: digest,
          uploadedAt: current?.uploadedAt ?? now,
          lastAttemptAt: now,
          attempts: 0,
        ),
      );

  /// Record that this replica does not know the relay to hold the blob [digest] any more.
  static Future<void> recordNotOnRelay(OcptProjectDatabase database, String digest) async {
    final current = await _recordOf(database, digest);
    if (current?.uploadedAt == null) {
      return;
    }

    await _upsert(
      database,
      digest,
      (current) => OcptAssetBlobTransferRow(
        digest: digest,
        lastAttemptAt: current?.lastAttemptAt,
        attempts: current?.attempts ?? 0,
        failure: current?.failure,
      ),
    );
  }

  /// Record that a try of the blob [digest] failed at [now] for [failure], one more failure.
  static Future<void> recordFailure(
    OcptProjectDatabase database,
    String digest,
    OcptAssetTransferFailure failure,
    DateTime now,
  ) => _upsert(
    database,
    digest,
    (current) => OcptAssetBlobTransferRow(
      digest: digest,
      uploadedAt: current?.uploadedAt,
      lastAttemptAt: now,
      attempts: (current?.attempts ?? 0) + 1,
      failure: failure.name,
    ),
  );

  /// Read the row of [digest], or null when it has none.
  static Future<OcptAssetBlobTransferRow?> _recordOf(OcptProjectDatabase database, String digest) =>
      (database.select(
        database.ocptAssetBlobTransfersTable,
      )..where((table) => table.digest.equals(digest))).getSingleOrNull();

  /// Write the row of [digest] that [next] makes from the one it has.
  static Future<void> _upsert(
    OcptProjectDatabase database,
    String digest,
    OcptAssetBlobTransferRow Function(OcptAssetBlobTransferRow? current) next,
  ) async {
    final current = await _recordOf(database, digest);
    final row = next(current).toCompanion(false);
    // Written as it is, nulls included: a success clears the failure the failures before it left.
    await database
        .into(database.ocptAssetBlobTransfersTable)
        .insert(row, onConflict: DoUpdate((_) => row));
  }
}
