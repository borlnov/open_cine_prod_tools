// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_asset_arrivals_throttle.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_reader.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

/// The part of the sync manager that runs the transfer of the files of owned assets (the
/// continuity photos, the storyboard images, the floor plan underlays) beside a sync session: it
/// starts and stops an [OcptAssetTransferService] with the session, makes it catch up each time the
/// session is back in sync, and describes what a device shows of those files.
///
/// It knows nothing of the modes: they reach it through `OcptSyncManager`, which forwards to it.
class OcptAssetTransferHub {
  /// The logger the transfers and the reader log through.
  final LogsHelper _logger;

  /// Emits when the transfer of a file moved, or when the transfers started or stopped.
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// The files that arrived, told no more than once a second.
  final OcptAssetArrivalsThrottle _arrivals = OcptAssetArrivalsThrottle();

  /// The running transfer of the files of owned assets, or null when none is running.
  OcptAssetTransferService? _transfers;

  /// The reader turning the files and the transfer rows into what a device shows, built on first
  /// use.
  OcptAssetTransferReader? _reader;

  /// The subscription piping the running transfers' changes onto [_changes].
  StreamSubscription<void>? _forwarder;

  /// The subscription feeding [_arrivals] with the running transfers' downloads.
  StreamSubscription<OcptAssetKind>? _arrivalsForwarder;

  /// The subscription to the running session's status, which makes the transfers catch up.
  StreamSubscription<OcptSyncStatus>? _statusListener;

  /// Whether a catch-up ran since the session was last in sync after not being, which the next
  /// in-sync status runs again when false.
  bool _hasCaughtUp = false;

  /// This replica's id as the running session was started with, or null when none is running.
  String? _deviceId;

  /// Emit when a file of an owned asset arrived, was sent or failed, and when the transfers started
  /// or stopped with the session: whoever shows them reads [describe] again.
  Stream<void> get changes => _changes.stream;

  /// Emit the kinds of the files that arrived on this device, at most once a second, the last
  /// arrival of a burst always told. Sends and failures emit nothing.
  Stream<Set<OcptAssetKind>> get arrivals => _arrivals.stream;

  /// Tell whether transfers run.
  bool get isRunning => _transfers != null;

  /// Class constructor
  OcptAssetTransferHub({required this._logger});

  /// Start the transfer of the files of the owned assets of the project behind [session], kept in
  /// the file [projectFilePath], over [storage], and make it catch up now when the session is in
  /// sync and each time it comes back to it. [onFilesRemoved] is called when the files of erased
  /// people were removed from this device.
  Future<void> start({
    required OcptSyncSession session,
    required OcptProjectDatabase database,
    required String projectFilePath,
    required OcptRemoteStorage storage,
    required String deviceId,
    Future<void> Function()? onFilesRemoved,
  }) async {
    final transfers = OcptAssetTransferService(
      logger: _logger.createSubLogger(subCategory: 'asset_transfer'),
      database: database,
      projectFilePath: projectFilePath,
      storage: storage,
      pushChangesets: session.pushLocalEditsNow,
      onFilesRemoved: onFilesRemoved,
    );
    _transfers = transfers;
    _deviceId = deviceId;
    transfers.start();
    _forwarder = transfers.changes.listen((_) => announceChanged());
    _arrivalsForwarder = transfers.arrivals.listen(_arrivals.add);

    _hasCaughtUp = false;
    void onStatus(OcptSyncStatus status) {
      if (status is OcptSyncStatusInSync) {
        if (!_hasCaughtUp) {
          _hasCaughtUp = true;
          unawaited(transfers.catchUp());
        }
      } else if (status is! OcptSyncStatusSyncing) {
        _hasCaughtUp = false;
        transfers.fallBehind();
      }
    }

    onStatus(session.status);
    _statusListener = session.statusStream.listen(onStatus);
    announceChanged();
  }

  /// Have the transfers catch up at the next in-sync status, whichever sync run brings it: what a
  /// return to the foreground needs, since the connection it cut may have failed an upload that
  /// nothing else resends while the status never went through offline.
  void rearm() {
    _hasCaughtUp = false;
    _transfers?.fallBehind();
  }

  /// Stop the running transfers, if any, and tell [changes] when there were some.
  Future<void> stop() async {
    await _statusListener?.cancel();
    _statusListener = null;
    await _forwarder?.cancel();
    _forwarder = null;
    await _arrivalsForwarder?.cancel();
    _arrivalsForwarder = null;
    _arrivals.flush();
    final transfers = _transfers;
    _transfers = null;
    _deviceId = null;
    await transfers?.stop();
    if (transfers != null) {
      announceChanged();
    }
  }

  /// Send the files of the owned assets [assetIds], whose rows were just written: their
  /// thumbnails, then the changesets through [pushChangesets], then their images. Without running
  /// transfers only [pushChangesets] runs. It never throws.
  Future<void> announceAssetsAdded(
    List<String> assetIds, {
    required Future<void> Function() pushChangesets,
  }) async {
    final transfers = _transfers;
    if (transfers == null) {
      await pushChangesets();
      return;
    }

    await transfers.noteAssetsAdded(assetIds);
  }

  /// Fetch ahead the images of the owned assets [assetIds], replacing the ones named before. Does
  /// nothing when no transfer runs.
  void prefetch(Set<String> assetIds) => _transfers?.prefetch(assetIds);

  /// Fetch the image of the owned asset [assetId] now, and answer how it came out; with no running
  /// transfer, [OcptBlobStatus.unsupported].
  Future<OcptBlobStatus> requestImage(String assetId) async =>
      await _transfers?.requestImage(assetId) ?? OcptBlobStatus.unsupported;

  /// Describe what a device shows of the files of the continuity photos of [database], the file of
  /// the project at [projectFilePath]. A project with no running transfer has nothing moving; one
  /// paired with a relay has its missing images told as elsewhere.
  Future<OcptAssetTransferOverview> describe({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) {
    final transfers = _transfers;

    return _readerOf().describe(
      database: database,
      projectFilePath: projectFilePath,
      isShared: transfers != null,
      isRelaySupported: transfers?.isRelaySupported ?? true,
      downloadingImages: transfers?.downloadingImages ?? const {},
      ownDeviceId: _deviceId,
    );
  }

  /// Describe the file of every document and receipt of [database], by asset id, the file of the
  /// project being at [projectFilePath]. A project neither paired with a relay nor transferring is
  /// described as not shared.
  Future<Map<String, OcptDocumentFileState>> describeDocuments({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) {
    final transfers = _transfers;

    return _readerOf().describeDocuments(
      database: database,
      projectFilePath: projectFilePath,
      isShared: transfers != null,
      isRelaySupported: transfers?.isRelaySupported ?? true,
      downloading: transfers?.downloadingImages ?? const {},
    );
  }

  /// Tell [changes] that the state of the files moved.
  void announceChanged() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  /// Get the reader, built on first use.
  OcptAssetTransferReader _readerOf() => _reader ??= OcptAssetTransferReader(
    logger: _logger.createSubLogger(subCategory: 'asset_reader'),
  );

  /// Stop the transfers and close [changes].
  Future<void> dispose() async {
    await stop();
    await _changes.close();
    await _arrivals.dispose();
  }
}
