// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_fetch_ahead.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

/// How long [OcptAssetTransferService] waits before trying again a thumbnail the relay did not hold
/// yet: after the first, the second and the third failure. Past them it waits for the next ping of
/// new work, which is what an upload by another device announces.
const ocptDefaultAssetRetryDelays = [
  Duration(seconds: 2),
  Duration(seconds: 5),
  Duration(seconds: 15),
];

/// Move the files of the owned assets of one project (the continuity photos, the storyboard
/// images, the floor plan underlays) between this replica and its remote storage, as blobs keyed by
/// their digest.
///
/// It knows nothing of what a file shows: an asset with a relative path and a digest has files to
/// move, and any device that holds one may upload it. The three ways it works:
///
/// - **On add** ([noteAssetAdded]): once the row is written, the thumbnail goes up, then
///   [pushChangesets] sends the row, then the image goes up, so that a device that receives the row
///   finds its thumbnail already there.
/// - **On receive**: a thumbnail is fetched as soon as the row of its asset is on this device (the
///   table of assets is watched). A relay that does not hold it yet answers "unknown blob", and the
///   fetch is tried again after [retryDelays], then at each ping of
///   [OcptRemoteStorage.newWorkStream]. An image is fetched ahead for the assets whose kind calls
///   for it ([ocptIsAssetFetchedAhead]) and those [prefetch] names, and on demand for
///   [requestImage].
/// - **On connection** ([catchUp]): the blobs the relay lacks are uploaded, and what is wanted and
///   missing here is fetched.
///
/// A file written here goes through [OcptOwnedImageStore], so a download is kept only if it hashes
/// to its digest. Nothing is ever deleted. Nothing blocks the caller: every method answers when it
/// is done and none throws, a failure being recorded in `asset_blob_transfers` and shown as a state
/// ([changes] announces that something moved). A relay that does not carry blobs
/// ([isRelaySupported] false) stops every transfer until the next [catchUp].
class OcptAssetTransferService extends AbsOcptService {
  /// How many files move at once.
  static const _parallelism = 4;

  /// How long a burst of changes waits before [changes] announces it.
  static const _announceDelay = Duration(milliseconds: 100);

  /// How long a burst of writes to the assets, or of pings, waits before the files they call for
  /// are looked for.
  static const _scanDelay = Duration(milliseconds: 200);

  /// The project's writable file.
  final OcptProjectDatabase database;

  /// The path of the project file, which the relative paths of the assets are resolved against.
  final String projectFilePath;

  /// The transport the blobs travel through.
  final OcptRemoteStorage storage;

  /// Push the changesets of this replica, or null for a replica that has none to push: what
  /// [noteAssetAdded] waits for between the thumbnail and the image.
  final Future<void> Function()? pushChangesets;

  /// How long to wait before each new try of a blob the relay did not hold.
  final List<Duration> retryDelays;

  /// What writes a downloaded file.
  final OcptOwnedImageStore store;

  /// Get the current time.
  final DateTime Function() _now;

  /// What [changes] emits.
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// What [arrivals] emits.
  final StreamController<OcptAssetKind> _arrivals = StreamController<OcptAssetKind>.broadcast();

  /// The ids of the assets whose image is fetched ahead.
  final Set<String> _prefetchedAssetIds = {};

  /// The ids of the assets whose image somebody asked for.
  final Set<String> _demandedAssetIds = {};

  /// The fetches in flight, by the path of the file written: two assets may hold one picture.
  final Map<String, Future<OcptBlobStatus>> _fetches = {};

  /// The uploads in flight, by digest: a file goes up once at a time, whoever asks. Each tells
  /// whether it is settled, as [_uploadOnce] does.
  final Map<String, Future<bool>> _uploads = {};

  /// The catch-up running, or null when none is.
  Future<void>? _catchUpRun;

  /// Whether a catch-up was asked for while another ran, which one more run answers.
  bool _isCatchUpQueued = false;

  /// The digests of the images being downloaded.
  final Set<String> _downloadingImages = {};

  /// The timers waiting to try a file again, by its path.
  final Map<String, Timer> _retryTimers = {};

  /// Whether [start] has run and [stop] has not been called since.
  bool _isRunning = false;

  /// Whether the relay carries blobs, as far as the last call told.
  bool _isRelaySupported = true;

  /// The subscription to the new work the storage announces.
  StreamSubscription<void>? _newWorkSubscription;

  /// The subscription to the writes made to the table of assets.
  StreamSubscription<Object?>? _assetsSubscription;

  /// The timer that looks for the files wanted once the writes paused.
  Timer? _scanTimer;

  /// The timer that announces a burst of changes.
  Timer? _announceTimer;

  /// Tell whether the relay carries blobs, as far as the last call to it could tell: false after an
  /// older relay answered no route, until the next [catchUp] asks again.
  bool get isRelaySupported => _isRelaySupported;

  /// Tell whether [start] has run and [stop] has not been called since.
  bool get isRunning => _isRunning;

  /// Get the digests of the images being downloaded right now.
  Set<String> get downloadingImages => Set.unmodifiable(_downloadingImages);

  /// Emit, shortly after it happened, that a file arrived, a blob was sent or a transfer failed:
  /// whoever shows the state of the files reads it again. Carries nothing else.
  Stream<void> get changes => _changes.stream;

  /// Emit the kind of the asset each file downloaded here belongs to, one event per file. A send,
  /// a failure and a file already here emit nothing.
  Stream<OcptAssetKind> get arrivals => _arrivals.stream;

  /// Class constructor
  ///
  /// [retryDelays] and [now] are what a test replaces.
  OcptAssetTransferService({
    required super.logger,
    required this.database,
    required this.projectFilePath,
    required this.storage,
    this.pushChangesets,
    this.retryDelays = ocptDefaultAssetRetryDelays,
    this.store = const OcptOwnedImageStore(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Start reacting to the assets that arrive and to the new work the relay announces. Does
  /// nothing when already started. Nothing moves until a row arrives, a ping comes or [catchUp] is
  /// called.
  void start() {
    if (_isRunning) {
      return;
    }
    _isRunning = true;

    _newWorkSubscription = storage.newWorkStream.listen((_) => _scheduleScan(retryFailed: true));
    _assetsSubscription = database
        .tableUpdates(TableUpdateQuery.onTable(database.ocptAssetsTable))
        .listen((_) => _scheduleScan());
  }

  /// Stop every transfer and release what was held: the subscriptions, the timers and [changes].
  /// Safe to call more than once, and before [start].
  Future<void> stop() async {
    _isRunning = false;
    await _newWorkSubscription?.cancel();
    _newWorkSubscription = null;
    await _assetsSubscription?.cancel();
    _assetsSubscription = null;
    _scanTimer?.cancel();
    _scanTimer = null;
    _announceTimer?.cancel();
    _announceTimer = null;
    for (final timer in _retryTimers.values) {
      timer.cancel();
    }
    _retryTimers.clear();
    if (!_changes.isClosed) {
      await _changes.close();
    }
    if (!_arrivals.isClosed) {
      await _arrivals.close();
    }
  }

  /// Send the files of the asset [assetId], which was just added: the thumbnail, then the
  /// changesets ([pushChangesets]), then the image. Answers once the image went, or could not.
  ///
  /// What could not go (no connection, a relay that is full) stays to be sent by the next
  /// [catchUp]; an asset with no files to move is left alone.
  Future<void> noteAssetAdded(String assetId) => noteAssetsAdded([assetId]);

  /// Send the files of the assets [assetIds], which were just added, as [noteAssetAdded] sends
  /// those of one, with a single [pushChangesets] between their thumbnails and their images.
  Future<void> noteAssetsAdded(List<String> assetIds) => _guarded('noteAssetsAdded', () async {
    if (!_isRunning || !_isRelaySupported) {
      await pushChangesets?.call();
      return;
    }

    final added = assetIds.toSet();
    final files = [
      for (final asset in await OcptAssetTransferOps.loadOwnedFiles(database))
        if (added.contains(asset.assetId)) asset,
    ];
    if (files.isEmpty) {
      return;
    }

    await _runPooled([
      for (final asset in files)
        if (asset.thumbnailDigest case final digest?) () => _upload(digest, asset.thumbnailPath),
    ]);
    await pushChangesets?.call();
    await _runPooled([
      for (final asset in files) () => _upload(asset.imageDigest, asset.imagePath),
    ]);
  });

  /// Fetch ahead, from now on, the image of each asset of [assetIds], replacing the ones named
  /// before. The images already on this device are left alone.
  void prefetch(Set<String> assetIds) {
    _prefetchedAssetIds
      ..clear()
      ..addAll(assetIds);
    _scheduleScan();
  }

  /// Fetch the image of the asset [assetId] now, and answer how it came out: [OcptBlobStatus.ok]
  /// when it is on this device, [OcptBlobStatus.unknownBlob] when the relay does not hold it.
  ///
  /// The asset is then wanted for as long as the transfers run, so that it is tried again at each
  /// ping of new work. An asset with no image to fetch answers [OcptBlobStatus.unknownBlob].
  Future<OcptBlobStatus> requestImage(String assetId) async {
    var status = OcptBlobStatus.unknownBlob;
    await _guarded('requestImage', () async {
      final files = await OcptAssetTransferOps.loadOwnedFilesOf(database, assetId);
      if (files == null) {
        return;
      }

      _demandedAssetIds.add(assetId);
      status = await _fetch(files.imageDigest, files.imagePath, kind: files.kind, isImage: true);
    });

    return status;
  }

  /// Bring the relay and this device level, as a connection that is back needs: ask the relay which
  /// blobs it holds, send what it lacks (the thumbnails first), then fetch what is wanted and
  /// missing here. A relay that does not carry blobs ends it there.
  ///
  /// One catch-up runs at a time: asked for again meanwhile, one more runs after it, never two at
  /// once, and every caller waits for the run that answers it.
  Future<void> catchUp() {
    final running = _catchUpRun;
    if (running != null) {
      _isCatchUpQueued = true;

      return running;
    }

    return _catchUpRun = _guarded('catchUp', () async {
      try {
        do {
          _isCatchUpQueued = false;
          await _catchUpOnce();
        } while (_isCatchUpQueued && _isRunning);
      } finally {
        _catchUpRun = null;
      }
    });
  }

  /// Run one catch-up: see [catchUp].
  Future<void> _catchUpOnce() async {
    if (!_isRunning) {
      return;
    }

    final listed = await storage.listBlobs();
    final ids = listed.value;
    if (listed.status == OcptBlobStatus.unsupported) {
      _isRelaySupported = false;
      _signalChange();
      return;
    }
    if (!listed.status.isSuccess || ids == null) {
      return;
    }
    _isRelaySupported = true;

    final onRelay = ids.toSet();
    final records = await OcptAssetTransferOps.loadRecords(database);
    final thumbnails = <Future<void> Function()>[];
    final images = <Future<void> Function()>[];
    for (final files in await OcptAssetTransferOps.loadOwnedFiles(database)) {
      final pairs = [
        (files.thumbnailDigest, files.thumbnailPath, thumbnails),
        (files.imageDigest, files.imagePath, images),
      ];
      for (final (digest, relativePath, queue) in pairs) {
        if (digest == null || !_exists(relativePath)) {
          continue;
        }

        if (onRelay.contains(digest)) {
          if (records[digest]?.uploadedAt == null) {
            await OcptAssetTransferOps.recordOnRelay(database, digest, _now());
          }
        } else {
          await OcptAssetTransferOps.recordNotOnRelay(database, digest);
          queue.add(() => _upload(digest, relativePath));
        }
      }
    }

    // Every thumbnail is on the relay before an image leaves, since a batch runs in parallel.
    await _runPooled(thumbnails);
    await _runPooled(images);
    await _fetchWanted(isRetry: false);
    _signalChange();
  }

  /// Send the file at [relativePath] as the blob [digest], once at a time for a digest, unless it
  /// is not on this device. A failed upload frees its digest, so that the next pass sends it again;
  /// whoever waited for an upload that did not reach the relay sends the file once more itself,
  /// since the pass it belongs to may be the last one for a while.
  Future<void> _upload(String digest, String relativePath) async {
    final running = _uploads[digest];
    if (running != null && await running) {
      return;
    }

    final resending = _uploads[digest];
    if (resending != null) {
      await resending;
      return;
    }

    final uploading = _uploadOnce(digest, relativePath);
    _uploads[digest] = uploading;
    try {
      await uploading;
    } finally {
      unawaited(_uploads.remove(digest));
    }
  }

  /// Send the file at [relativePath] as the blob [digest] and record how it came out. Tell whether
  /// it is settled: false when the relay could not be reached, so that sending it again may work.
  Future<bool> _uploadOnce(String digest, String relativePath) async {
    if (!_isRunning || !_isRelaySupported) {
      return true;
    }

    final file = File(ocptAssetLocalPathOf(projectFilePath, relativePath));
    if (!file.existsSync()) {
      return true;
    }

    var isSettled = true;
    final put = await storage.putBlob(digest, await file.readAsBytes());
    switch (put.status) {
      case OcptBlobStatus.ok:
        await OcptAssetTransferOps.recordOnRelay(database, digest, _now());
      case OcptBlobStatus.unsupported:
        _isRelaySupported = false;
      case OcptBlobStatus.payloadTooLarge:
        await _recordFailure(digest, OcptAssetTransferFailure.payloadTooLarge);
      case OcptBlobStatus.quotaExceeded:
        await _recordFailure(digest, OcptAssetTransferFailure.quotaExceeded);
      case OcptBlobStatus.rejected:
        await _recordFailure(digest, OcptAssetTransferFailure.rejected);
      case OcptBlobStatus.unknownBlob:
      case OcptBlobStatus.unreachable:
        isSettled = false;
        await _recordFailure(digest, OcptAssetTransferFailure.unreachable);
    }
    _signalChange();

    return isSettled;
  }

  /// Fetch the blob [digest] to [relativePath], once at a time for a file, and answer how it came
  /// out. A file already on this device is [OcptBlobStatus.ok] with nothing asked.
  Future<OcptBlobStatus> _fetch(
    String digest,
    String relativePath, {
    required OcptAssetKind kind,
    required bool isImage,
  }) async {
    final running = _fetches[relativePath];
    if (running != null) {
      return running;
    }

    final fetching = _fetchOnce(digest, relativePath, kind: kind, isImage: isImage);
    _fetches[relativePath] = fetching;
    try {
      return await fetching;
    } finally {
      unawaited(_fetches.remove(relativePath));
    }
  }

  /// Fetch the blob [digest] to [relativePath] and settle what its answer calls for.
  Future<OcptBlobStatus> _fetchOnce(
    String digest,
    String relativePath, {
    required OcptAssetKind kind,
    required bool isImage,
  }) async {
    if (_exists(relativePath)) {
      return OcptBlobStatus.ok;
    }
    if (!_isRunning || !_isRelaySupported) {
      return OcptBlobStatus.unsupported;
    }

    if (isImage) {
      _downloadingImages.add(digest);
      _signalChange();
    }
    var status = OcptBlobStatus.unreachable;
    try {
      final got = await storage.getBlob(digest);
      status = got.status;
      final bytes = got.value;
      if (status == OcptBlobStatus.ok && bytes != null) {
        final isKept = await store.writeDownloaded(
          projectFilePath: projectFilePath,
          relativePath: relativePath,
          bytes: bytes,
          digest: digest,
        );
        if (isKept) {
          if (!_arrivals.isClosed) {
            _arrivals.add(kind);
          }
          _retryTimers.remove(relativePath)?.cancel();
          await OcptAssetTransferOps.recordOnRelay(database, digest, _now());
        } else {
          status = OcptBlobStatus.rejected;
          await _recordFailure(digest, OcptAssetTransferFailure.digestMismatch);
        }
      } else if (status == OcptBlobStatus.unknownBlob) {
        await _recordFailure(digest, OcptAssetTransferFailure.unknownBlob);
        await _scheduleRetry(digest, relativePath, kind: kind, isImage: isImage);
      } else if (status == OcptBlobStatus.unsupported) {
        _isRelaySupported = false;
      } else {
        await _recordFailure(
          digest,
          status == OcptBlobStatus.rejected
              ? OcptAssetTransferFailure.rejected
              : OcptAssetTransferFailure.unreachable,
        );
      }
    } finally {
      _downloadingImages.remove(digest);
      _signalChange();
    }

    return status;
  }

  /// Try the blob [digest] again after the delay its failures so far call for, if one is left.
  Future<void> _scheduleRetry(
    String digest,
    String relativePath, {
    required OcptAssetKind kind,
    required bool isImage,
  }) async {
    final records = await OcptAssetTransferOps.loadRecords(database);
    final attempts = records[digest]?.attempts ?? 0;
    if (!_isRunning || attempts < 1 || attempts > retryDelays.length) {
      return;
    }

    _retryTimers.remove(relativePath)?.cancel();
    _retryTimers[relativePath] = Timer(retryDelays[attempts - 1], () {
      _retryTimers.remove(relativePath);
      if (_isRunning) {
        unawaited(
          _guarded('retry', () async {
            if (await _isStillWanted(relativePath)) {
              await _fetch(digest, relativePath, kind: kind, isImage: isImage);
            }
          }),
        );
      }
    });
  }

  /// Tell whether the file at [relativePath] is still one to fetch: a thumbnail always, an image
  /// while its asset is fetched ahead, is prefetched or was asked for.
  Future<bool> _isStillWanted(String relativePath) async {
    final wanted = await _wantedMissing();

    return wanted.any((blob) => blob.path == relativePath);
  }

  /// Get the blobs this device wants and lacks: every thumbnail, and the image of each asset
  /// fetched ahead, prefetched or asked for.
  Future<List<({String digest, String path, OcptAssetKind kind, bool isImage})>>
  _wantedMissing() async {
    final wanted = <({String digest, String path, OcptAssetKind kind, bool isImage})>[];
    for (final files in await OcptAssetTransferOps.loadOwnedFiles(database)) {
      final thumbnailDigest = files.thumbnailDigest;
      if (thumbnailDigest != null && !_exists(files.thumbnailPath)) {
        wanted.add((
          digest: thumbnailDigest,
          path: files.thumbnailPath,
          kind: files.kind,
          isImage: false,
        ));
      }
      final isImageWanted =
          files.isFetchedAhead ||
          _prefetchedAssetIds.contains(files.assetId) ||
          _demandedAssetIds.contains(files.assetId);
      if (isImageWanted && !_exists(files.imagePath)) {
        wanted.add((
          digest: files.imageDigest,
          path: files.imagePath,
          kind: files.kind,
          isImage: true,
        ));
      }
    }

    return wanted;
  }

  /// Fetch every blob [_wantedMissing] lists, the thumbnails first. At a ping ([isRetry]) only the
  /// ones that already failed are asked for again, which is what a new upload by another device
  /// answers; elsewhere all of them are.
  Future<void> _fetchWanted({required bool isRetry}) async {
    final wanted = await _wantedMissing();
    final records = isRetry
        ? await OcptAssetTransferOps.loadRecords(database)
        : const <String, OcptAssetBlobTransferRow>{};
    wanted.sort((a, b) => (a.isImage ? 1 : 0).compareTo(b.isImage ? 1 : 0));
    await _runPooled([
      for (final blob in wanted)
        if (!isRetry || records[blob.digest]?.failure != null)
          () => _fetch(blob.digest, blob.path, kind: blob.kind, isImage: blob.isImage),
    ]);
  }

  /// Run [tasks], [_parallelism] at a time. One that fails, as on a full disk, is logged and
  /// leaves the others to run.
  Future<void> _runPooled(List<Future<void> Function()> tasks) async {
    for (var start = 0; start < tasks.length; start += _parallelism) {
      final end = start + _parallelism < tasks.length ? start + _parallelism : tasks.length;
      await Future.wait([for (final task in tasks.sublist(start, end)) _guarded('file', task)]);
    }
  }

  /// Look for the files wanted once the writes of the assets, or the pings, paused.
  void _scheduleScan({bool retryFailed = false}) {
    if (!_isRunning) {
      return;
    }

    _scanTimer?.cancel();
    _scanTimer = Timer(_scanDelay, () {
      _scanTimer = null;
      unawaited(_guarded('scan', () => _fetchWanted(isRetry: retryFailed)));
    });
  }

  /// Record that a try of [digest] failed for [failure].
  Future<void> _recordFailure(String digest, OcptAssetTransferFailure failure) =>
      OcptAssetTransferOps.recordFailure(database, digest, failure, _now());

  /// Tell whether the file at [relativePath] is on this device.
  bool _exists(String relativePath) =>
      File(ocptAssetLocalPathOf(projectFilePath, relativePath)).existsSync();

  /// Announce on [changes], once the burst that is going on has paused.
  void _signalChange() {
    if (_announceTimer != null || _changes.isClosed) {
      return;
    }

    _announceTimer = Timer(_announceDelay, () {
      _announceTimer = null;
      if (!_changes.isClosed) {
        _changes.add(null);
      }
    });
  }

  /// Run [body], logging by type what it throws: nothing a transfer does may reach the caller,
  /// since the project is in use and a photo missing is a state to show, not an error.
  Future<void> _guarded(String operation, Future<void> Function() body) async {
    try {
      await body();
    } catch (error, stackTrace) {
      logger.w('The asset transfer step $operation failed: ${error.runtimeType}', null, stackTrace);
    }
  }
}
