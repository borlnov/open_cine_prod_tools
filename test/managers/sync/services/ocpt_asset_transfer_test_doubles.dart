// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';

/// The id of the blob [bytes].
String blobIdOf(List<int> bytes) => sha256.convert(bytes).toString();

/// A photo of a test: the two files, as bytes, with their digests.
class TestPhoto {
  /// The id of the asset.
  final String assetId;

  /// The bytes of the image.
  final Uint8List image;

  /// The bytes of the thumbnail.
  final Uint8List thumbnail;

  /// The digest of the image.
  String get imageDigest => blobIdOf(image);

  /// The digest of the thumbnail.
  String get thumbnailDigest => blobIdOf(thumbnail);

  /// The path of the image relative to the project file.
  String get imagePath => ocptOwnedImageRelativePath(assetId: assetId, contentDigest: imageDigest);

  /// The path of the thumbnail relative to the project file.
  String get thumbnailPath => ocptOwnedImageThumbnailPathOf(imagePath);

  /// Create the photo [assetId] whose files hold [name].
  TestPhoto(this.assetId, String name)
    : image = Uint8List.fromList(utf8.encode('image of $name')),
      thumbnail = Uint8List.fromList(utf8.encode('thumbnail of $name'));
}

/// One device of the transfer tests: its project file in its own folder.
class TestDevice {
  /// The folder holding the project file and the files beside it.
  final Directory directory;

  /// The project file.
  final OcptProjectDatabase database;

  /// The path of the project file.
  String get projectFilePath => '${directory.path}/movie.ocpt';

  /// Class constructor
  TestDevice._(this.directory, this.database);

  /// Write the row of [photo], a picture of [kind], and its files when [withFiles].
  Future<void> addPhoto(
    TestPhoto photo, {
    bool withFiles = true,
    bool withThumbnail = true,
    OcptAssetKind kind = OcptAssetKind.onSetPhoto,
    String? personId,
  }) async {
    if (personId != null) {
      await addPerson(personId);
    }
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: photo.assetId,
            kind: kind,
            path: photo.imagePath,
            addedAt: DateTime(2026),
            personId: Value(personId),
            contentDigest: Value(photo.imageDigest),
            thumbnailDigest: Value(withThumbnail ? photo.thumbnailDigest : null),
            byteLength: Value(photo.image.length),
          ),
        );
    if (withFiles) {
      await writeFile(photo.imagePath, photo.image);
      await writeFile(photo.thumbnailPath, photo.thumbnail);
    }
  }

  /// Write the person [personId] when there is none.
  Future<void> addPerson(String personId) => database
      .into(database.ocptPeopleTable)
      .insert(OcptPeopleTableCompanion.insert(id: personId), mode: InsertMode.insertOrIgnore);

  /// Delete the person [personId] as the erasure leaves a project: the person's row and their
  /// assets deleted, their paths emptied, and the fact of the erasure written.
  Future<void> erase(String personId, {List<String> assetIds = const []}) =>
      database.transaction(() async {
        await addPerson(personId);
        await (database.update(
          database.ocptAssetsTable,
        )..where((table) => table.id.isIn(assetIds))).write(
          OcptAssetsTableCompanion(
            isDeleted: const Value(true),
            path: const Value(''),
            label: const Value(''),
            personId: Value(personId),
          ),
        );
        await database
            .into(database.ocptPersonErasuresTable)
            .insert(
              OcptPersonErasuresTableCompanion.insert(personId: personId, erasedAt: DateTime(2026)),
            );
      });

  /// Write [bytes] at [relativePath] beside the project file.
  Future<void> writeFile(String relativePath, List<int> bytes) async {
    final file = File(ocptAssetLocalPathOf(projectFilePath, relativePath));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  /// Tell whether the file at [relativePath] is on this device.
  bool has(String relativePath) =>
      File(ocptAssetLocalPathOf(projectFilePath, relativePath)).existsSync();

  /// Create a device in a new temporary folder.
  static Future<TestDevice> create() async {
    final directory = await Directory.systemTemp.createTemp('ocpt_asset_transfer_');

    return createIn(directory);
  }

  /// Create a device whose project file is in [directory].
  static Future<TestDevice> createIn(Directory directory) async {
    await directory.create(recursive: true);

    return TestDevice._(directory, OcptProjectDatabase(File('${directory.path}/movie.ocpt')));
  }

  /// Close the project file and remove the folder.
  Future<void> close() async {
    await database.close();
    await directory.delete(recursive: true);
  }
}

/// An in-memory [OcptRemoteStorage] holding blobs, which records every blob call in [log] and can
/// play an older relay, an offline relay, or one that hands out the wrong bytes.
class BlobMemoryStorage implements OcptRemoteStorage {
  /// The blobs held, by id.
  final Map<String, Uint8List> blobs = {};

  /// What happened, in order: `put:<id>`, `get:<id>`, `list`, `push` (written by the test).
  final List<String> log = [];

  /// Whether the relay is an older one with no blob routes.
  bool isOld = false;

  /// Whether the relay cannot be reached.
  bool isOffline = false;

  /// Whether the relay carries blobs but deletes none, as one older than the deletion does.
  bool cannotDelete = false;

  /// Whether the relay answers an error, as a proxy or a busy relay does.
  bool isRefusing = false;

  /// How many bytes of listings were handed out.
  int listBytes = 0;

  /// How many times each blob was sent, by id.
  final Map<String, int> putCounts = {};

  /// How many of the next sends fail as a connection cut does.
  int cutPuts = 0;

  /// How long a fetch takes to answer.
  Duration latency = Duration.zero;

  /// While set, a fetch waits for it to complete before it answers.
  Completer<void>? getGate;

  /// How many fetches are waiting to answer.
  int runningGets = 0;

  /// The most fetches that ever waited to answer at once.
  int peakGets = 0;

  /// How many bytes were handed out.
  int bytesSent = 0;

  /// While set, a send waits for it to complete before it answers.
  Completer<void>? putGate;

  /// While set, a listing waits for it to complete before it answers.
  Completer<void>? listGate;

  /// The ids whose bytes are answered as these other bytes.
  final Map<String, Uint8List> corrupted = {};

  /// What announces new work.
  // ignore: close_sinks, a test double that lives as long as its test
  final StreamController<void> pings = StreamController<void>.broadcast();

  /// Get how many fetches were asked.
  int get getCount => log.where((line) => line.startsWith('get:')).length;

  /// Emit a ping each time the test asks for one.
  @override
  Stream<void> get newWorkStream => pings.stream;

  /// Emit nothing.
  @override
  Stream<String> get presenceStream => const Stream.empty();

  /// Accept the envelope.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) async =>
      const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: OcptSequenceNumber.zero);

  /// Answer an empty log.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) async => const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: []);

  /// Accept the snapshot.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) async => const StatusWithExtraInfo(status: OcptRemoteStorageStatus.ok);

  /// Answer no snapshot.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() async => const ResultWithStatus(status: OcptRemoteStorageStatus.ok);

  /// Answer that the transport has no history calls.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> replaceChangeset(
    OcptStoredChangeset changeset, {
    required String replacedDigest,
  }) async => const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unsupported);

  /// Answer that the transport has no history calls.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, String>> readHistoryMark() async =>
      const ResultWithStatus(status: OcptRemoteStorageStatus.unsupported);

  /// Answer that the transport has no history calls.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> writeHistoryMark(String? mark) async =>
      const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unsupported);

  /// Drop the payload.
  @override
  void sendPresence(String opaquePayload) {}

  /// Keep the blob, as a relay does.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) async {
    log.add('put:$blobId');
    putCounts[blobId] = (putCounts[blobId] ?? 0) + 1;
    await putGate?.future;
    if (cutPuts > 0) {
      cutPuts--;

      return const StatusWithExtraInfo(status: OcptBlobStatus.unreachable);
    }
    final refusal = _refusal();
    if (refusal != null) {
      return StatusWithExtraInfo(status: refusal);
    }
    blobs[blobId] = bytes;

    return const StatusWithExtraInfo(status: OcptBlobStatus.ok);
  }

  /// Answer the blob, or unknown.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) async {
    log.add('get:$blobId');
    runningGets++;
    peakGets = runningGets > peakGets ? runningGets : peakGets;
    await Future<void>.delayed(latency);
    await getGate?.future;
    runningGets--;
    final refusal = _refusal();
    if (refusal != null) {
      return ResultWithStatus(status: refusal);
    }
    final bytes = corrupted[blobId] ?? blobs[blobId];

    bytesSent += bytes?.length ?? 0;

    return bytes == null
        ? const ResultWithStatus(status: OcptBlobStatus.unknownBlob)
        : ResultWithStatus(status: OcptBlobStatus.ok, value: bytes);
  }

  /// Tell whether the blob is held.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) async {
    log.add('has:$blobId');
    final refusal = _refusal();
    if (refusal != null) {
      return StatusWithExtraInfo(status: refusal);
    }

    return StatusWithExtraInfo(
      status: blobs.containsKey(blobId) ? OcptBlobStatus.ok : OcptBlobStatus.unknownBlob,
    );
  }

  /// Drop the blob, as a relay does.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId) async {
    log.add('delete:$blobId');
    if (cannotDelete) {
      return const StatusWithExtraInfo(status: OcptBlobStatus.unsupported);
    }
    final refusal = _refusal();
    if (refusal != null) {
      return StatusWithExtraInfo(status: refusal);
    }
    blobs.remove(blobId);

    return const StatusWithExtraInfo(status: OcptBlobStatus.ok);
  }

  /// List the ids held.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() async {
    log.add('list');
    await listGate?.future;
    final refusal = _refusal();
    if (refusal != null) {
      return ResultWithStatus(status: refusal);
    }

    listBytes += blobs.keys.fold(0, (total, id) => total + id.length + 3);

    return ResultWithStatus(status: OcptBlobStatus.ok, value: blobs.keys.toList()..sort());
  }

  /// Get why every call is refused, or null when it is not.
  OcptBlobStatus? _refusal() {
    if (isOld) {
      return OcptBlobStatus.unsupported;
    }

    if (isRefusing) {
      return OcptBlobStatus.rejected;
    }

    return isOffline ? OcptBlobStatus.unreachable : null;
  }
}

/// Wait, in real time, until [condition] holds, or fail after [timeout].
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('the condition never held');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// A store whose downloads cannot be written while [isFull], as on a full disk.
class FullDiskStore extends OcptOwnedImageStore {
  /// Whether nothing more can be written.
  bool isFull = true;

  /// Fail as a full disk does, or write the file.
  @override
  Future<bool> writeDownloaded({
    required String projectFilePath,
    required String relativePath,
    required Uint8List bytes,
    required String digest,
  }) {
    if (isFull) {
      return Future.error(const FileSystemException('No space left on device'));
    }

    return super.writeDownloaded(
      projectFilePath: projectFilePath,
      relativePath: relativePath,
      bytes: bytes,
      digest: digest,
    );
  }
}
