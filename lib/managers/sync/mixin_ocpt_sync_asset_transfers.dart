// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_asset_transfer_hub.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

/// What `OcptSyncManager` offers the modes about the files of owned assets, forwarded to an
/// [OcptAssetTransferHub] that runs beside the sync session.
mixin MixinOcptSyncAssetTransfers {
  /// The transfer of the files of owned assets beside the running session.
  @protected
  late final OcptAssetTransferHub assetTransfers = OcptAssetTransferHub(
    logger: assetTransfersLogger,
  );

  /// {@template open_cine_prod_tools.MixinOcptSyncAssetTransfers.assetTransfersLogger}
  /// Get the logger the transfers log through.
  /// {@endtemplate}
  @protected
  LogsHelper get assetTransfersLogger;

  /// Emit when a file of an owned asset arrived, was sent or failed, and when the transfers started
  /// or stopped with the session: whoever shows them reads again, with [describeAssetTransfers] for
  /// the continuity photos, or with the description of the documents.
  Stream<void> get assetTransferChanges => assetTransfers.changes;

  /// Emit the kinds of the files that arrived on this device, at most once a second: a mode showing
  /// pictures of those kinds reads its data again. Sends and failures emit nothing.
  Stream<Set<OcptAssetKind>> get assetArrivals => assetTransfers.arrivals;

  /// Tell whether files are being transferred: not before the first sync of a session ended, nor
  /// without a session.
  bool get isTransferringAssets => assetTransfers.isRunning;

  /// Push this replica's pending local edits right now.
  Future<void> pushLocalEditsNow();

  /// Send the files of the owned asset [assetId], whose row was just written: its thumbnail, then
  /// the changesets, then its image. Answers once they went or could not. A document or a receipt
  /// has no thumbnail, and its file is queued and not waited for. Without transfers the changesets
  /// alone are pushed, and a project that is not shared pushes nothing. It never throws.
  Future<void> announceAssetAdded(String assetId) => announceAssetsAdded([assetId]);

  /// Send the files of the owned assets [assetIds], whose rows were just written, as
  /// [announceAssetAdded] does one, but with one push of the changesets for all of them: their
  /// thumbnails, the changesets, their images.
  Future<void> announceAssetsAdded(List<String> assetIds) =>
      assetTransfers.announceAssetsAdded(assetIds, pushChangesets: pushLocalEditsNow);

  /// Fetch ahead the images of the owned assets [assetIds], replacing the ones named before: what a
  /// mode calls for the photos it is about to show. Does nothing for a project that is not shared.
  void prefetchAssets(Set<String> assetIds) => assetTransfers.prefetch(assetIds);

  /// Fetch the image of the owned asset [assetId] now, and answer how it came out. A project that
  /// is not shared answers [OcptBlobStatus.unsupported].
  Future<OcptBlobStatus> requestAssetImage(String assetId) => assetTransfers.requestImage(assetId);

  /// Describe what a device shows of the files of the continuity photos of [database], the file of
  /// the project at [projectFilePath]: which are on it, which are on their way, which the relay
  /// does not hold. A project with no running session is described as not shared.
  Future<OcptAssetTransferOverview> describeAssetTransfers({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => assetTransfers.describe(database: database, projectFilePath: projectFilePath);

  /// Describe what a device shows of the file of each document and receipt of [database], by asset
  /// id, the file of the project being at [projectFilePath].
  Future<Map<String, OcptDocumentFileState>> describeDocumentFiles({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => assetTransfers.describeDocuments(database: database, projectFilePath: projectFilePath);
}
