// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_fetch_ahead.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_transfer_state_of.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

/// Tell what a device shows of the files of the continuity photos of a project, and of its
/// documents and receipts ([describeDocuments]): which are on it, which the relay is known to
/// hold, and which the relay was asked for and does not hold.
///
/// It reads and never writes, and holds nothing: whether the project is shared and what the running
/// transfers are doing is handed in by the caller, so that a project with no session at all is
/// described too (nothing travels, the files are shown as they are).
class OcptAssetTransferReader extends AbsOcptService {
  /// How many times the relay must have been asked for a thumbnail, and not held it, before the
  /// thumbnail is told "not on the relay" rather than "on its way": the first try and the three
  /// that follow it.
  static const attemptsBeforeNotOnRelay = 4;

  /// Class constructor
  const OcptAssetTransferReader({required super.logger});

  /// Describe the files of every continuity photo of [database], whose project file is
  /// [projectFilePath]. The other owned pictures are fetched ahead and need no state told.
  ///
  /// [isShared] says a sync session is running and [isRelaySupported] that its relay carries files;
  /// [downloadingImages] holds the digests of the images being downloaded and [ownDeviceId] is this
  /// replica's id. The device that added an asset is read from the stamp of its path, and named by
  /// `sync_devices` when it is another one and has a name.
  Future<OcptAssetTransferOverview> describe({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required bool isShared,
    required bool isRelaySupported,
    required Set<String> downloadingImages,
    required String? ownDeviceId,
  }) async {
    final isTransferring = isShared && isRelaySupported;
    final isAwaitingTransfers = !isShared && await _isPaired(database);
    final files = [
      for (final asset in await OcptAssetTransferOps.loadOwnedFiles(database))
        if (asset.kind == OcptAssetKind.onSetPhoto) asset,
    ];
    final records = await OcptAssetTransferOps.loadRecords(database);
    final authors = isTransferring ? await _authorsOf(database) : const <String, String>{};
    final names = isTransferring ? await _deviceNames(database) : const <String, String>{};

    final entries = <String, OcptAssetTransferEntry>{};
    for (final asset in files) {
      final isThumbnailOnDevice = _exists(projectFilePath, asset.thumbnailPath);
      final isImageOnDevice = _exists(projectFilePath, asset.imagePath);
      final thumbnailRecord = asset.thumbnailDigest == null ? null : records[asset.thumbnailDigest];
      final imageRecord = records[asset.imageDigest];
      final author = authors[asset.assetId];
      entries[asset.assetId] = OcptAssetTransferEntry(
        state: ocptAssetTransferStateOf(
          isTransferring: isTransferring,
          isThumbnailOnDevice: isThumbnailOnDevice,
          isImageOnDevice: isImageOnDevice,
          isImageOnRelay: imageRecord?.uploadedAt != null,
          isThumbnailNotOnRelay: _isNotOnRelay(thumbnailRecord),
        ),
        isImageDownloading: downloadingImages.contains(asset.imageDigest),
        isImageNotOnRelay: isTransferring && !isImageOnDevice && _isNotOnRelay(imageRecord),
        isThumbnailOnDevice: isThumbnailOnDevice,
        isImageOnDevice: isImageOnDevice,
        isImageElsewhere: isAwaitingTransfers && !isImageOnDevice,
        deviceName: author == null || author == ownDeviceId ? null : names[author],
      );
    }

    return OcptAssetTransferOverview(
      isRelayWithoutBlobs: isShared && !isRelaySupported,
      entries: entries,
    );
  }

  /// Describe the file of every document and receipt of [database] the project owns, by asset id,
  /// with the same arguments as [describe]; [downloading] holds the digests of the files being
  /// downloaded. A project paired with a relay is shared, whether or not its transfers run.
  ///
  /// A file on this device is [OcptDocumentFileState.onDevice], or
  /// [OcptDocumentFileState.tooLargeForRelay] while the relay is known to have refused it. A file
  /// that is not is what the last try met, or [OcptDocumentFileState.missing] when the project is
  /// not shared, nothing being able to bring it.
  Future<Map<String, OcptDocumentFileState>> describeDocuments({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required bool isShared,
    required bool isRelaySupported,
    required Set<String> downloading,
  }) async {
    final records = await OcptAssetTransferOps.loadRecords(database);
    final isKeptElsewhere = isShared || await _isPaired(database);

    return {
      for (final asset in await OcptAssetTransferOps.loadOwnedFiles(database))
        if (ocptIsDocumentAssetKind(asset.kind))
          asset.assetId: _documentStateOf(
            isShared: isKeptElsewhere,
            isRelaySupported: isRelaySupported,
            isOnDevice: _exists(projectFilePath, asset.imagePath),
            isDownloading: downloading.contains(asset.imageDigest),
            record: records[asset.imageDigest],
          ),
    };
  }

  /// Decide what is shown of a document whose transfers stand as [record] says.
  OcptDocumentFileState _documentStateOf({
    required bool isShared,
    required bool isRelaySupported,
    required bool isOnDevice,
    required bool isDownloading,
    required OcptAssetBlobTransferRow? record,
  }) {
    final failure = record?.failure;
    if (isOnDevice) {
      final isRefused =
          isShared &&
          record?.uploadedAt == null &&
          failure == OcptAssetTransferFailure.payloadTooLarge.name;

      return isRefused ? OcptDocumentFileState.tooLargeForRelay : OcptDocumentFileState.onDevice;
    }
    if (!isShared) {
      return OcptDocumentFileState.missing;
    }
    if (!isRelaySupported) {
      return OcptDocumentFileState.relayWithoutFiles;
    }
    if (isDownloading) {
      return OcptDocumentFileState.downloading;
    }
    if (failure == OcptAssetTransferFailure.unknownBlob.name) {
      return OcptDocumentFileState.notOnRelay;
    }
    if (failure == OcptAssetTransferFailure.notWritten.name) {
      return OcptDocumentFileState.notWritten;
    }
    final hasFailed =
        failure == OcptAssetTransferFailure.unreachable.name ||
        failure == OcptAssetTransferFailure.rejected.name ||
        failure == OcptAssetTransferFailure.digestMismatch.name;

    return hasFailed ? OcptDocumentFileState.unreachable : OcptDocumentFileState.elsewhere;
  }

  /// Tell whether the project of [database] is paired with a relay.
  Future<bool> _isPaired(OcptProjectDatabase database) async =>
      (await database.select(database.ocptSyncPairingsTable).get()).isNotEmpty;

  /// Tell whether [record] says the relay was asked for the blob enough times and does not hold it.
  bool _isNotOnRelay(OcptAssetBlobTransferRow? record) =>
      record != null &&
      record.failure == OcptAssetTransferFailure.unknownBlob.name &&
      record.attempts >= attemptsBeforeNotOnRelay;

  /// Tell whether the file at [relativePath] is on this device.
  bool _exists(String projectFilePath, String relativePath) =>
      File(ocptAssetLocalPathOf(projectFilePath, relativePath)).existsSync();

  /// Get the id of the device that wrote the path of each asset, by asset id.
  Future<Map<String, String>> _authorsOf(OcptProjectDatabase database) async {
    final rows =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (table) => table.targetTableName.equals('assets') & table.columnName.equals('path'),
            ))
            .get();

    return {for (final row in rows) row.rowId: row.deviceId};
  }

  /// Get the name each device goes by, by device id, for those that have one.
  Future<Map<String, String>> _deviceNames(OcptProjectDatabase database) async {
    final rows = await (database.select(
      database.ocptSyncDevicesTable,
    )..where((table) => table.isDeleted.equals(false))).get();

    return {
      for (final row in rows)
        if (row.displayName.isNotEmpty) row.deviceId: row.displayName,
    };
  }
}
