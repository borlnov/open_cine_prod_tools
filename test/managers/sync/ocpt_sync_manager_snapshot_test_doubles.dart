// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_manifest.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// An in-memory [OcptRemoteStorage] holding at most one uploaded snapshot — everything
/// `publishSnapshot`/`joinFromRelay` need of a transport, and nothing about a network.
class FakeRemoteStorage implements OcptRemoteStorage {
  /// The last snapshot uploaded, or null before any.
  (OcptSnapshotDescriptor, Uint8List)? uploaded;

  /// When set, the status every request/response call answers instead of succeeding.
  OcptRemoteStorageStatus? failWith;

  /// The controller behind [newWorkStream].
  final StreamController<void> _newWorkController = StreamController<void>.broadcast();

  /// Emit the pings the test adds to the controller.
  @override
  Stream<void> get newWorkStream => _newWorkController.stream;

  /// Emit nothing.
  @override
  Stream<String> get presenceStream => const Stream.empty();

  /// Accept the envelope, answering with sequence zero.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) async =>
      const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: OcptSequenceNumber.zero);

  /// Answer with an empty log.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) async => const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: []);

  /// Fail with the canned failure when there is one, otherwise keep the snapshot as the latest.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) async {
    final failure = failWith;
    if (failure != null) {
      return StatusWithExtraInfo(status: failure);
    }
    uploaded = (descriptor, bytes);

    return const StatusWithExtraInfo(status: OcptRemoteStorageStatus.ok);
  }

  /// Fail with the canned failure when there is one, otherwise answer with the snapshot uploaded
  /// last.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() async {
    final failure = failWith;
    if (failure != null) {
      return ResultWithStatus(status: failure);
    }

    return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: uploaded);
  }

  /// Answer that the transport carries no blobs.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) async =>
      const StatusWithExtraInfo(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) async =>
      const ResultWithStatus(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) async =>
      const StatusWithExtraInfo(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId) async =>
      const StatusWithExtraInfo(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() async =>
      const ResultWithStatus(status: OcptBlobStatus.unsupported);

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

  /// Close the controller behind [newWorkStream].
  Future<void> dispose() => _newWorkController.close();
}

/// Get [snapshot] as a relay would hold it once [statements] were run on the database it packs,
/// unpacked for that into [workspace].
(OcptSnapshotDescriptor, Uint8List) rewrittenSnapshot(
  (OcptSnapshotDescriptor, Uint8List) snapshot,
  List<String> statements,
  Directory workspace,
) {
  final (descriptor, bytes) = snapshot;
  final file = File(p.join(workspace.path, 'snapshot.db'));
  final rewritten = Archive();
  for (final entry in ZipDecoder().decodeBytes(bytes).files) {
    var content = entry.readBytes()!;
    if (entry.name == ocptPackageDatabaseEntry) {
      file.writeAsBytesSync(content);
      final database = sqlite3.open(file.path);
      for (final statement in statements) {
        database.execute(statement);
      }
      database.dispose();
      content = file.readAsBytesSync();
    }
    rewritten.addFile(ArchiveFile.bytes(entry.name, content));
  }
  final encoded = ZipEncoder().encodeBytes(rewritten);

  return (
    OcptSnapshotDescriptor(
      snapshotId: descriptor.snapshotId,
      sequenceUpTo: descriptor.sequenceUpTo,
      byteLength: encoded.length,
      contentDigest: sha256.convert(encoded).toString(),
    ),
    encoded,
  );
}

/// A secrets manager whose secure storage never answers.
class UnavailableSecretsManager extends OcptSecretsManager {
  /// Report the storage as unavailable.
  @override
  bool get isAvailable => false;

  /// Class constructor
  UnavailableSecretsManager({required super.propertiesGetter, required super.confGetter});
}

/// A properties manager that cannot write which projects were joined.
class UnrecordingPropertiesManager extends OcptPropertiesManager {
  /// Answer that nothing was written.
  @override
  Future<bool> addJoinedProject({
    required String path,
    required String projectId,
    Iterable<String> screenplayIds = const [],
  }) async => false;
}

/// A properties manager noting whether the file of a join existed when its project was marked.
class WatchingPropertiesManager extends OcptPropertiesManager {
  /// Whether the project file existed at each mark, in order.
  final existed = <bool>[];

  /// Note whether the file is there, then write the mark.
  @override
  Future<bool> addJoinedProject({
    required String path,
    required String projectId,
    Iterable<String> screenplayIds = const [],
  }) {
    existed.add(File(path).existsSync());

    return super.addJoinedProject(path: path, projectId: projectId, screenplayIds: screenplayIds);
  }
}

/// A pairing service that fails to keep a pairing.
class FailingPairingService extends OcptPairingService {
  /// Class constructor
  FailingPairingService({required super.logger, required super.secretsManager});

  /// Raise, as a database or a disk refusing the write does.
  @override
  Future<void> savePairing({
    required OcptProjectDatabase database,
    required String projectId,
    required Uri relayBaseUri,
    required String token,
  }) async => throw const FileSystemException('refused');
}
