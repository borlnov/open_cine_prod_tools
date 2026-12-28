// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io' show FileSystemException;
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erased_asset_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erased_files_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_priority_lane.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_fetch_queue.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_relay_poll.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_fetch_ahead.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_owned_asset_files.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_wanted_asset_file.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_fetch_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_fetch_rank.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_relay_answer.dart';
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
///   table of assets is watched). An image is fetched ahead for the assets whose kind calls for it
///   ([ocptIsAssetFetchedAhead]) and those [prefetch] names, and on demand for [requestImage]. An
///   [OcptAssetFetchQueue] decides when each file is asked for; an [OcptAssetRelayPoll] decides
///   when a ping of [OcptRemoteStorage.newWorkStream] asks the relay what it holds, so that only
///   that is asked for again.
/// - **On connection** ([catchUp]): the blobs the relay lacks are uploaded, and what is wanted and
///   missing here is fetched.
///
/// **Documents and receipts** ([ocptIsDocumentAssetKind]) are never fetched unless asked for
/// ([requestImage]), have their own [OcptAssetFetchQueue], and are sent and fetched one at a time
/// on a lane of their own, so that they never take the places of the pictures nor share a slow line
/// between files that each have to arrive within the transport's timeout. On that lane a download
/// somebody asked for goes before the files still to be sent, and no caller adding files waits for
/// a document to go.
///
/// A blob the relay refused as too large is not sent again by the same instance: it would refuse it
/// again, at the cost of the whole upload.
///
/// A file written here goes through [OcptOwnedImageStore], so a download is kept only if it hashes
/// to its digest, and only while a live row still names it.
///
/// **The files of erased people** are the one thing deleted ([OcptErasedAssetOps]): from this
/// device as soon as the erasure is in the project, then from the relay, except a blob a row to
/// keep holds too, which is sent again if the relay lacks it. Every catch-up deletes whatever its
/// listing shows of them, so that a relay that could not be reached, one that deletes nothing and
/// a device that sends a file again are all answered at the next one. Nothing blocks the caller: every method answers when it
/// is done and none throws, a failure being recorded in `asset_blob_transfers` and shown as a state
/// ([changes] announces that something moved). A relay that does not carry blobs
/// ([isRelaySupported] false) stops every transfer until the next [catchUp].
class OcptAssetTransferService extends AbsOcptService {
  /// How many files are uploaded at once.
  static const _parallelism = 4;

  /// Up to how many awaited files the relay is asked about one by one rather than for its list.
  static const _askedOneByOne = 4;

  /// How long to wait after each listing that failed, the last one repeating.
  static const _listingRetryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
  ];

  /// How long a burst of changes waits before [changes] announces it.
  static const _announceDelay = Duration(milliseconds: 100);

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

  /// How long at least between two listings of the relay asked for by pings.
  final Duration pingListingInterval;

  /// What writes a downloaded file.
  final OcptOwnedImageStore store;

  /// What removes the files of erased people from this device.
  final OcptErasedFilesService erasedFiles;

  /// Called when files of erased people were removed from this device, or null.
  final Future<void> Function()? onFilesRemoved;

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

  /// The uploads in flight, by digest: a file goes up once at a time, whoever asks. Each tells
  /// whether it is settled, as [_uploadOnce] does.
  final Map<String, Future<bool>> _uploads = {};

  /// The catch-up running, or null when none is.
  Future<void>? _catchUpRun;

  /// Whether a catch-up was asked for while another ran, which one more run answers.
  bool _isCatchUpQueued = false;

  /// The digests of the images being downloaded.
  final Set<String> _downloadingImages = {};

  /// The sweep of the files of erased people under way, or null when none is.
  Future<void>? _erasureRun;

  /// Whether the project moved while a sweep ran, which one more run answers.
  bool _isErasureQueued = false;

  /// The digests of erased files the last sweep took to the relay, to ask it nothing while they
  /// stay the same: a catch-up asks whatever they are.
  Set<String> _handledDigests = const {};

  /// The writes and removals of files under way, which [stop] waits for.
  final Set<Future<void>> _writes = {};

  /// The digests of the blobs the relay refused as too large.
  final Set<String> _tooLargeDigests = {};

  /// What runs the calls of the documents and receipts one at a time.
  final OcptPriorityLane _documentLane = OcptPriorityLane();

  /// What decides when each missing picture is fetched.
  late final OcptAssetFetchQueue _queue;

  /// What decides when each document somebody asked for is fetched.
  late final OcptAssetFetchQueue _documentQueue;

  /// Whether [start] has run and [stop] has not been called since.
  bool _isRunning = false;

  /// Whether the relay carries blobs, as far as the last call told.
  bool _isRelaySupported = true;

  /// The subscription to the new work the storage announces.
  StreamSubscription<void>? _newWorkSubscription;

  /// The subscription to the writes made to the table of assets.
  StreamSubscription<Object?>? _assetsSubscription;

  /// The subscription to the writes an erasure makes.
  StreamSubscription<Object?>? _erasureSubscription;

  /// What decides when a ping asks the relay what it holds.
  late final OcptAssetRelayPoll _poll;

  /// The timer that runs again a catch-up whose listing failed, or null.
  Timer? _catchUpRetryTimer;

  /// How many listings of the catch-up failed in a row.
  int _catchUpFailures = 0;

  /// The timer that announces a burst of changes.
  Timer? _announceTimer;

  /// Tell whether the relay carries blobs, as far as the last call to it could tell: false after an
  /// older relay answered no route, until the next [catchUp] asks again.
  bool get isRelaySupported => _isRelaySupported;

  /// Tell whether [start] has run and [stop] has not been called since.
  bool get isRunning => _isRunning;

  /// Get the digests of the images being downloaded right now.
  Set<String> get downloadingImages => Set.unmodifiable(_downloadingImages);

  /// Emit, shortly after it happened, that a blob was sent or could not be, and that the fetch of a
  /// continuity photo moved: whoever shows the state of the files reads it again. Carries nothing
  /// else. The fetch of a storyboard image or an underlay is told by [arrivals] alone.
  Stream<void> get changes => _changes.stream;

  /// Emit the kind of the asset each file downloaded here belongs to, one event per file. A send,
  /// a failure and a file already here emit nothing.
  Stream<OcptAssetKind> get arrivals => _arrivals.stream;

  /// Class constructor
  ///
  /// [retryDelays], [pingListingInterval] and [now] are what a test replaces. [erasedFiles]
  /// defaults to a service logging through [logger].
  OcptAssetTransferService({
    required super.logger,
    required this.database,
    required this.projectFilePath,
    required this.storage,
    this.pushChangesets,
    this.retryDelays = ocptDefaultAssetRetryDelays,
    this.pingListingInterval = const Duration(seconds: 3),
    this.store = const OcptOwnedImageStore(),
    this.onFilesRemoved,
    OcptErasedFilesService? erasedFiles,
    DateTime Function()? now,
  }) : erasedFiles = erasedFiles ?? OcptErasedFilesService(logger: logger),
       _now = now ?? DateTime.now {
    _queue = OcptAssetFetchQueue(
      logger: logger,
      loadWanted: _wantedMissing,
      fetch: _fetch,
      retryDelays: retryDelays,
      now: _now,
    );
    _documentQueue = OcptAssetFetchQueue(
      logger: logger,
      loadWanted: _wantedDocuments,
      fetch: _fetch,
      retryDelays: retryDelays,
      parallelism: 1,
      now: _now,
    );
    _poll = OcptAssetRelayPoll(
      ask: _askRelay,
      interval: pingListingInterval,
      failureDelays: _listingRetryDelays,
    );
    _queue.onNewWanted = _poll.reset;
    _documentQueue.onNewWanted = _poll.reset;
  }

  /// Start reacting to the assets that arrive and to the new work the relay announces. Does
  /// nothing when already started. Nothing moves until a row arrives, a ping comes or [catchUp] is
  /// called.
  void start() {
    if (_isRunning) {
      return;
    }
    _isRunning = true;

    _newWorkSubscription = storage.newWorkStream.listen((_) => _poll.ping());
    _assetsSubscription = database
        .tableUpdates(TableUpdateQuery.onTable(database.ocptAssetsTable))
        .listen((_) {
          _queue.scheduleScan();
          _documentQueue.scheduleScan();
        });
    // What an erasure writes, here or received: the assets, and the facts that name the person.
    _erasureSubscription = database
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            database.ocptAssetsTable,
            database.ocptPersonErasuresTable,
            database.ocptLocalErasuresTable,
          ]),
        )
        .listen((_) => _scheduleErasure());
    _scheduleErasure();
  }

  /// Stop every transfer and release what was held: the subscriptions, the timers and [changes].
  /// Safe to call more than once, and before [start].
  Future<void> stop() async {
    _isRunning = false;
    await _newWorkSubscription?.cancel();
    _newWorkSubscription = null;
    await _assetsSubscription?.cancel();
    _assetsSubscription = null;
    await _erasureSubscription?.cancel();
    _erasureSubscription = null;
    _queue.stop();
    _documentQueue.stop();
    _poll.stop();
    _catchUpRetryTimer?.cancel();
    _catchUpRetryTimer = null;
    _announceTimer?.cancel();
    _announceTimer = null;
    // A file half written would outlive a project closed and deleted at once.
    await Future.wait(_writes.toList());
    if (!_changes.isClosed) {
      await _changes.close();
    }
    if (!_arrivals.isClosed) {
      await _arrivals.close();
    }
  }

  /// Send the files of the asset [assetId], which was just added: the thumbnail, then the
  /// changesets ([pushChangesets]), then the image. Answers once the image went, or could not; the
  /// file of a document or receipt is queued and not waited for.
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
      for (final asset in files)
        if (!ocptIsDocumentAssetKind(asset.kind)) () => _upload(asset.imageDigest, asset.imagePath),
    ]);
    // Queued and not waited for: the pictures of the next call must not wait for a slow line.
    for (final asset in files) {
      if (ocptIsDocumentAssetKind(asset.kind)) {
        unawaited(
          _guarded('document', () => _upload(asset.imageDigest, asset.imagePath, isDocument: true)),
        );
      }
    }
  });

  /// Fetch ahead, from now on, the image of each asset of [assetIds], replacing the ones named
  /// before. The images already on this device are left alone, and naming the same assets again
  /// asks for nothing.
  void prefetch(Set<String> assetIds) {
    if (assetIds.length == _prefetchedAssetIds.length &&
        _prefetchedAssetIds.containsAll(assetIds)) {
      return;
    }

    _prefetchedAssetIds
      ..clear()
      ..addAll(assetIds);
    _queue.scheduleScan();
  }

  /// Fetch the image of the asset [assetId], or the file of a document, now, and answer how it came
  /// out: [OcptBlobStatus.ok]
  /// when it is on this device, [OcptBlobStatus.unknownBlob] when the relay does not hold it.
  ///
  /// The asset is then wanted for as long as the transfers run, so that it is tried again until it
  /// arrives. An asset with no image to fetch answers [OcptBlobStatus.unknownBlob].
  Future<OcptBlobStatus> requestImage(String assetId) async {
    var status = OcptBlobStatus.unknownBlob;
    await _guarded('requestImage', () async {
      final files = await OcptAssetTransferOps.loadOwnedFiles(database);
      final asset = files.where((candidate) => candidate.assetId == assetId).firstOrNull;
      if (asset == null) {
        return;
      }

      _demandedAssetIds.add(assetId);
      if (_exists(asset.imagePath)) {
        status = OcptBlobStatus.ok;
        return;
      }
      if (!_isRunning || !_isRelaySupported) {
        status = OcptBlobStatus.unsupported;
        return;
      }

      final queue = ocptIsDocumentAssetKind(asset.kind) ? _documentQueue : _queue;
      final outcome = await queue.fetchNow(
        OcptWantedAssetFile(
          path: asset.imagePath,
          digest: asset.imageDigest,
          kind: asset.kind,
          rank: OcptAssetFetchRank.asked,
          copyPaths: _pathsByDigest(files)[asset.imageDigest]!..remove(asset.imagePath),
        ),
      );
      status = switch (outcome) {
        OcptAssetFetchOutcome.arrived => OcptBlobStatus.ok,
        OcptAssetFetchOutcome.refused => OcptBlobStatus.rejected,
        OcptAssetFetchOutcome.unreachable => OcptBlobStatus.unreachable,
        OcptAssetFetchOutcome.dropped => OcptBlobStatus.unsupported,
        OcptAssetFetchOutcome.absent => OcptBlobStatus.unknownBlob,
        OcptAssetFetchOutcome.writeFailed => OcptBlobStatus.notWritten,
      };
    });

    return status;
  }

  /// Bring the relay and this device level, as a connection that is back needs: ask the relay which
  /// blobs it holds, send what it lacks (the thumbnails first), then fetch what is wanted and
  /// missing here. A relay that does not carry blobs ends it there.
  ///
  /// One catch-up runs at a time: asked for again meanwhile, one more runs after it, never two at
  /// once, and every caller waits for the run that answers it.
  Future<void> catchUp() async {
    await _runCatchUp();
    // The documents go last and are not part of the run, so that one on a slow line does not hold
    // back the next run.
    await _documentLane.idle;
  }

  /// Run the catch-up, or join the one running and ask for one more after it.
  Future<void> _runCatchUp() {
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

    _catchUpRetryTimer?.cancel();
    _catchUpRetryTimer = null;
    final listed = await storage.listBlobs();
    final ids = listed.value;
    if (listed.status == OcptBlobStatus.unsupported) {
      _isRelaySupported = false;
      _signalChange();
      return;
    }
    if (!listed.status.isSuccess || ids == null) {
      _retryCatchUp();
      return;
    }
    _catchUpFailures = 0;
    _isRelaySupported = true;

    final onRelay = ids.toSet();
    final erased = await OcptErasedAssetOps.loadDigests(database);
    onRelay.removeAll(await _deleteBlobs(erased.toErase.intersection(onRelay)));
    final records = await OcptAssetTransferOps.loadRecords(database);
    final thumbnails = <Future<void> Function()>[];
    final images = <Future<void> Function()>[];
    final documents = <Future<void> Function()>[];
    for (final files in await OcptAssetTransferOps.loadOwnedFiles(database)) {
      final isDocument = ocptIsDocumentAssetKind(files.kind);
      final pairs = [
        (files.thumbnailDigest, files.thumbnailPath, thumbnails),
        (files.imageDigest, files.imagePath, isDocument ? documents : images),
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
          final isOnLane = identical(queue, documents);
          queue.add(() => _upload(digest, relativePath, isDocument: isOnLane));
        }
      }
    }

    // Every thumbnail is on the relay before an image leaves, since a batch runs in parallel.
    await _runPooled(thumbnails);
    await _runPooled(images);
    _queue.onListing(onRelay, isReconnection: true);
    _documentQueue.onListing(onRelay, isReconnection: true);
    await _queue.drain();
    for (final send in documents) {
      unawaited(_guarded('document', send));
    }
    _signalChange();
  }

  /// Run the catch-up again after a delay that grows while its listing keeps failing: without it
  /// nothing is sent until the next connection.
  void _retryCatchUp() {
    if (!_isRunning) {
      return;
    }

    final last = _listingRetryDelays.length - 1;
    _catchUpRetryTimer = Timer(
      _listingRetryDelays[_catchUpFailures < last ? _catchUpFailures : last],
      () => unawaited(catchUp()),
    );
    _catchUpFailures++;
  }

  /// Send the file at [relativePath] as the blob [digest], once at a time for a digest, unless it
  /// is not on this device. A failed upload frees its digest, so that the next pass sends it again;
  /// whoever waited for an upload that did not reach the relay sends the file once more itself,
  /// since the pass it belongs to may be the last one for a while.
  Future<void> _upload(String digest, String relativePath, {bool isDocument = false}) async {
    final running = _uploads[digest];
    if (running != null && await running) {
      return;
    }

    final resending = _uploads[digest];
    if (resending != null) {
      await resending;
      return;
    }

    final uploading = isDocument
        ? _documentLane.run(() => _uploadOnce(digest, relativePath))
        : _uploadOnce(digest, relativePath);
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
    if (!_isRunning || !_isRelaySupported || _tooLargeDigests.contains(digest)) {
      return true;
    }

    final bytes = await store.read(projectFilePath: projectFilePath, relativePath: relativePath);
    if (bytes == null) {
      return true;
    }

    var isSettled = true;
    final put = await storage.putBlob(digest, bytes);
    switch (put.status) {
      case OcptBlobStatus.ok:
        await OcptAssetTransferOps.recordOnRelay(database, digest, _now());
        // The person may have been erased while the file was going.
        if ((await OcptErasedAssetOps.loadDigests(database)).toErase.contains(digest)) {
          await _deleteBlobs({digest});
        }
      case OcptBlobStatus.unsupported:
        _isRelaySupported = false;
      case OcptBlobStatus.payloadTooLarge:
        _tooLargeDigests.add(digest);
        await _recordFailure(digest, OcptAssetTransferFailure.payloadTooLarge);
      case OcptBlobStatus.quotaExceeded:
        await _recordFailure(digest, OcptAssetTransferFailure.quotaExceeded);
      case OcptBlobStatus.rejected:
        await _recordFailure(digest, OcptAssetTransferFailure.rejected);
      // No upload writes on this device: unreachable is the only answer it can stand for.
      case OcptBlobStatus.notWritten:
      case OcptBlobStatus.unknownBlob:
      case OcptBlobStatus.unreachable:
        isSettled = false;
        await _recordFailure(digest, OcptAssetTransferFailure.unreachable);
    }
    _signalChange();

    return isSettled;
  }

  /// Fetch [file], copying it from a file of the project holding the same bytes when there is one.
  Future<OcptAssetFetchOutcome> _fetch(OcptWantedAssetFile file) async {
    if (!_isRunning || !_isRelaySupported || _exists(file.path)) {
      return OcptAssetFetchOutcome.dropped;
    }

    for (final copyPath in file.copyPaths.where(_exists)) {
      final bytes = await _readCopy(copyPath);
      if (bytes == null) {
        continue;
      }
      final copied = await _write(file, bytes);
      // A damaged copy is refused, and the file is then asked of the relay.
      if (copied != OcptAssetFetchOutcome.refused) {
        return copied;
      }
    }

    // Only the continuity photos and the documents show how their files travel. A storyboard image
    // or an underlay is told by [arrivals], and a signal for each would have the on-set mode read
    // everything again for the whole of a download.
    final isDocument = ocptIsDocumentAssetKind(file.kind);
    final isStateShown = isDocument || file.kind == OcptAssetKind.onSetPhoto;
    final isImage = file.rank != OcptAssetFetchRank.thumbnail;
    if (isImage) {
      _downloadingImages.add(file.digest);
      if (isStateShown) {
        _signalChange();
      }
    }
    try {
      Future<ResultWithStatus<OcptBlobStatus, Uint8List>?> get() async =>
          _isRunning ? await storage.getBlob(file.digest) : null;
      // Every fetch of a document was asked for by somebody, so it goes before the sends.
      final got = isDocument ? await _documentLane.run(get, isUrgent: true) : await get();
      if (got == null || !_isRunning) {
        return OcptAssetFetchOutcome.dropped;
      }
      final bytes = got.value;

      switch (got.status) {
        case OcptBlobStatus.ok when bytes != null:
          final written = await _write(file, bytes);
          if (written == OcptAssetFetchOutcome.arrived) {
            await OcptAssetTransferOps.recordOnRelay(database, file.digest, _now());
          } else if (written == OcptAssetFetchOutcome.refused) {
            await _recordFailure(file.digest, OcptAssetTransferFailure.digestMismatch);
          }

          return written;
        case OcptBlobStatus.unknownBlob:
          await _recordFailure(file.digest, OcptAssetTransferFailure.unknownBlob);

          return OcptAssetFetchOutcome.absent;
        case OcptBlobStatus.unsupported:
          _isRelaySupported = false;
          _signalChange();

          return OcptAssetFetchOutcome.dropped;
        case OcptBlobStatus.rejected:
          // Any error of the relay or of a proxy, a busy one included: it is tried again.
          await _recordFailure(file.digest, OcptAssetTransferFailure.rejected);

          return OcptAssetFetchOutcome.unreachable;
        default:
          await _recordFailure(file.digest, OcptAssetTransferFailure.unreachable);

          return OcptAssetFetchOutcome.unreachable;
      }
    } finally {
      _downloadingImages.remove(file.digest);
      if (isStateShown) {
        _signalChange();
      }
    }
  }

  /// Read the file at [relativePath], or null when it cannot be read.
  Future<Uint8List?> _readCopy(String relativePath) async {
    Uint8List? bytes;
    try {
      bytes = await store.read(projectFilePath: projectFilePath, relativePath: relativePath);
    } on FileSystemException catch (error) {
      logger.w('A file could not be read: ${error.runtimeType}');
    }

    return bytes;
  }

  /// Write [bytes] as [file], unless the transfers stopped, and tell how it came out.
  Future<OcptAssetFetchOutcome> _write(OcptWantedAssetFile file, Uint8List bytes) async {
    if (!_isRunning) {
      return OcptAssetFetchOutcome.dropped;
    }

    final writing = _writeNamed(file, bytes);
    final settled = writing.then<void>((_) {}, onError: (_) {});
    _writes.add(settled);
    // Null while the write has not answered, as when it failed.
    ({bool isKept, bool isNamed})? written;
    try {
      written = await writing;
    } on FileSystemException catch (error) {
      logger.w('A downloaded file could not be written: ${error.runtimeType}');
    } finally {
      _writes.remove(settled);
    }

    if (written == null) {
      // On a full disk the row may not be written either: the outcome is told all the same.
      await _guarded(
        'record',
        () => _recordFailure(file.digest, OcptAssetTransferFailure.notWritten),
      );

      return OcptAssetFetchOutcome.writeFailed;
    }
    if (!written.isKept) {
      return OcptAssetFetchOutcome.refused;
    }
    if (!written.isNamed) {
      return OcptAssetFetchOutcome.dropped;
    }
    if (!_arrivals.isClosed) {
      _arrivals.add(file.kind);
    }

    return OcptAssetFetchOutcome.arrived;
  }

  /// Write [bytes] as [file] when they hash to its digest, then take it back unless a live row
  /// still names it: its row may have been deleted, or its person erased, while it was coming.
  Future<({bool isKept, bool isNamed})> _writeNamed(
    OcptWantedAssetFile file,
    Uint8List bytes,
  ) async {
    final isKept = await store.writeDownloaded(
      projectFilePath: projectFilePath,
      relativePath: file.path,
      bytes: bytes,
      digest: file.digest,
    );
    var isNamed = isKept;
    if (isKept) {
      final files = await OcptAssetTransferOps.loadOwnedFiles(database);
      isNamed = files.any(
        (asset) => asset.imagePath == file.path || asset.thumbnailPath == file.path,
      );
      if (!isNamed) {
        await store.takeBack(projectFilePath: projectFilePath, relativePaths: [file.path]);
      }
    }

    return (isKept: isKept, isNamed: isNamed);
  }

  /// Sweep the files of erased people now, or once more after the sweep that is running.
  void _scheduleErasure() {
    if (!_isRunning) {
      return;
    }
    if (_erasureRun != null) {
      _isErasureQueued = true;
      return;
    }

    final run = _guarded('erasure', () async {
      try {
        do {
          _isErasureQueued = false;
          await _sweepErased();
        } while (_isErasureQueued && _isRunning);
      } finally {
        _erasureRun = null;
      }
    });
    _erasureRun = run;
  }

  /// Remove the files of erased people from this device, then, when what is erased moved since the
  /// last time, from the relay, and send again a blob shared with a row to keep that it lacks.
  Future<void> _sweepErased() async {
    final sweeping = erasedFiles.sweep(database: database, projectFilePath: projectFilePath);
    // Waited for by [stop], as a write is; the calls to the relay are not.
    final settled = sweeping.then<void>((_) {}, onError: (_) {});
    _writes.add(settled);
    final swept = await sweeping;
    _writes.remove(settled);
    if (swept.value ?? false) {
      await onFilesRemoved?.call();
    }

    final erased = await OcptErasedAssetOps.loadDigests(database);
    final digests = {...erased.toErase, ...erased.shared};
    if (!_isRunning ||
        !_isRelaySupported ||
        (digests.length == _handledDigests.length && _handledDigests.containsAll(digests))) {
      return;
    }
    _handledDigests = digests;
    if (digests.isEmpty) {
      return;
    }

    final listed = await storage.listBlobs();
    final ids = listed.value;
    if (!listed.status.isSuccess || ids == null || !_isRunning) {
      return;
    }
    final onRelay = ids.toSet();
    await _deleteBlobs(erased.toErase.intersection(onRelay));

    final lacked = erased.shared.difference(onRelay);
    if (lacked.isEmpty) {
      return;
    }
    final files = await OcptAssetTransferOps.loadOwnedFiles(database);
    final paths = _pathsByDigest(files);
    for (final digest in lacked) {
      final path = paths[digest]?.where(_exists).firstOrNull;
      if (path != null) {
        await _upload(digest, path);
      }
    }
  }

  /// Ask the relay to delete the blobs [digests], and answer those it did. One it cannot take now
  /// ends the pass, and so does a relay that deletes nothing, which goes on carrying files: the
  /// next catch-up asks again.
  Future<Set<String>> _deleteBlobs(Set<String> digests) async {
    final deleted = <String>{};
    for (final digest in digests) {
      if (!_isRunning) {
        break;
      }
      final status = (await storage.deleteBlob(digest)).status;
      if (status == OcptBlobStatus.unsupported || status == OcptBlobStatus.unreachable) {
        break;
      }
      if (status == OcptBlobStatus.ok) {
        deleted.add(digest);
        await OcptAssetTransferOps.recordNotOnRelay(database, digest);
      }
    }

    return deleted;
  }

  /// Get the paths of the files of [assets], images and thumbnails, by the digest they hash to.
  Map<String, List<String>> _pathsByDigest(List<OcptOwnedAssetFiles> assets) {
    final paths = <String, List<String>>{};
    for (final asset in assets) {
      paths.putIfAbsent(asset.imageDigest, () => []).add(asset.imagePath);
      if (asset.thumbnailDigest case final digest?) {
        paths.putIfAbsent(digest, () => []).add(asset.thumbnailPath);
      }
    }

    return paths;
  }

  /// Get the files this device wants and lacks: every thumbnail, and the image of each asset
  /// fetched ahead, prefetched or asked for. None while the relay carries no files.
  Future<List<OcptWantedAssetFile>> _wantedMissing() async {
    if (!_isRunning || !_isRelaySupported) {
      return const [];
    }

    final assets = await OcptAssetTransferOps.loadOwnedFiles(database);
    final paths = _pathsByDigest(assets);
    OcptWantedAssetFile wanted(
      OcptOwnedAssetFiles asset,
      String digest,
      String path,
      OcptAssetFetchRank rank,
    ) => OcptWantedAssetFile(
      path: path,
      digest: digest,
      kind: asset.kind,
      rank: rank,
      copyPaths: [
        for (final other in paths[digest]!)
          if (other != path) other,
      ],
    );

    final missing = <OcptWantedAssetFile>[];
    for (final asset in assets) {
      if (ocptIsDocumentAssetKind(asset.kind)) {
        continue;
      }
      final thumbnailDigest = asset.thumbnailDigest;
      if (thumbnailDigest != null && !_exists(asset.thumbnailPath)) {
        missing.add(
          wanted(asset, thumbnailDigest, asset.thumbnailPath, OcptAssetFetchRank.thumbnail),
        );
      }
      final isAsked =
          _prefetchedAssetIds.contains(asset.assetId) || _demandedAssetIds.contains(asset.assetId);
      if ((isAsked || asset.isFetchedAhead) && !_exists(asset.imagePath)) {
        missing.add(
          wanted(
            asset,
            asset.imageDigest,
            asset.imagePath,
            isAsked ? OcptAssetFetchRank.asked : OcptAssetFetchRank.ahead,
          ),
        );
      }
    }

    return missing;
  }

  /// Get the documents somebody asked for and this device lacks. None while the relay carries no
  /// files.
  Future<List<OcptWantedAssetFile>> _wantedDocuments() async {
    if (!_isRunning || !_isRelaySupported || _demandedAssetIds.isEmpty) {
      return const [];
    }

    final assets = await OcptAssetTransferOps.loadOwnedFiles(database);
    final paths = _pathsByDigest(assets);

    return [
      for (final asset in assets)
        if (ocptIsDocumentAssetKind(asset.kind) &&
            _demandedAssetIds.contains(asset.assetId) &&
            !_exists(asset.imagePath))
          OcptWantedAssetFile(
            path: asset.imagePath,
            digest: asset.imageDigest,
            kind: asset.kind,
            rank: OcptAssetFetchRank.asked,
            copyPaths: [
              for (final other in paths[asset.imageDigest]!)
                if (other != asset.imagePath) other,
            ],
          ),
    ];
  }

  /// Run [tasks], [_parallelism] at a time. One that fails, as on a full disk, is logged and
  /// leaves the others to run.
  Future<void> _runPooled(List<Future<void> Function()> tasks) async {
    for (var start = 0; start < tasks.length; start += _parallelism) {
      final end = start + _parallelism < tasks.length ? start + _parallelism : tasks.length;
      await Future.wait([for (final task in tasks.sublist(start, end)) _guarded('file', task)]);
    }
  }

  /// Ask the relay which of the files awaited it holds, one by one when they are few, and tell the
  /// queue. Never while nothing can be written.
  Future<OcptAssetRelayAnswer> _askRelay() async {
    var answer = OcptAssetRelayAnswer.failed;
    await _guarded('ping', () async {
      // A document that cannot be written is left out rather than holding the pictures back.
      final areDocumentsAsked = !_documentQueue.isWritePaused;
      final awaited = {
        ..._queue.awaitedDigests,
        if (areDocumentsAsked) ..._documentQueue.awaitedDigests,
      };
      if (_isRunning && _isRelaySupported && awaited.isEmpty && !areDocumentsAsked) {
        answer = OcptAssetRelayAnswer.held;
        return;
      }
      if (!_isRunning || !_isRelaySupported || awaited.isEmpty) {
        answer = OcptAssetRelayAnswer.nothingAwaited;
        return;
      }
      if (_queue.isWritePaused || _catchUpRun != null) {
        answer = OcptAssetRelayAnswer.held;
        return;
      }

      final held = await _heldAmong(awaited);
      if (held == null || !_isRunning) {
        return;
      }

      final hasBrought = [
        _queue.onListing(held),
        if (areDocumentsAsked) _documentQueue.onListing(held),
      ].contains(true);
      answer = hasBrought ? OcptAssetRelayAnswer.brought : OcptAssetRelayAnswer.nothing;
    });

    return answer;
  }

  /// Get what the relay holds among [awaited] at least, or null when it could not tell.
  Future<Set<String>?> _heldAmong(Set<String> awaited) async {
    if (awaited.length > _askedOneByOne) {
      final listed = await storage.listBlobs();

      return listed.status.isSuccess ? listed.value?.toSet() : null;
    }

    final held = <String>{};
    var hasFailed = false;
    for (final digest in awaited) {
      final status = (await storage.hasBlob(digest)).status;
      if (status == OcptBlobStatus.ok) {
        held.add(digest);
      } else if (status != OcptBlobStatus.unknownBlob) {
        hasFailed = true;
      }
    }

    return hasFailed && held.isEmpty ? null : held;
  }

  /// Record that a try of [digest] failed for [failure].
  Future<void> _recordFailure(String digest, OcptAssetTransferFailure failure) =>
      OcptAssetTransferOps.recordFailure(database, digest, failure, _now());

  /// Tell whether the file at [relativePath] is on this device.
  bool _exists(String relativePath) =>
      store.holds(projectFilePath: projectFilePath, relativePath: relativePath);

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
