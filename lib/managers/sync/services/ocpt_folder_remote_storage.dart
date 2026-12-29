// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:crypto/crypto.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_transport_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:path/path.dart' as p;

/// An [OcptRemoteStorage] over a plain directory, usable with no network at all and, on desktop,
/// over any file-sync client.
///
/// [directory] holds, beside the `history-mark` file, three subdirectories this transport creates
/// as needed:
///
/// - `changesets/`, one file per appended [OcptChangesetEnvelope], named by its own sequence
///   number zero-padded to [_sequenceNumberWidth] digits (`0000000001.json`, …) — a directory
///   listing already sorts by name in sequence order, which is exactly what [readSince] walks.
///   [replaceChangeset] writes one under a temporary name and renames it over the held one, unless
///   the held one is no longer the content it was made from.
/// - `snapshots/`, the `<snapshotId>.json`/`<snapshotId>.bin` pair of the last uploaded snapshot
///   alone, plus a `LATEST` marker file holding its id, the one [fetchLatestSnapshot] returns.
/// - `blobs/`, one file per blob, named by its id (the lowercase hex SHA-256 of its bytes), written
///   under a temporary name and renamed so that a reader never meets half of one. A folder has no
///   cap and no quota of its own.
///
/// Built on nothing but `dart:io` and `package:path`: no drift, no Flutter, no network — the same
/// boundary [OcptRemoteStorage] itself draws, kept here so this class can be exercised, and used,
/// from a plain Dart isolate.
class OcptFolderRemoteStorage implements OcptRemoteStorage {
  /// The zero-padding width of a changeset file's name — wide enough that a project's whole
  /// history, appended one changeset at a time, never runs out of digits.
  static const _sequenceNumberWidth = 10;

  /// The name of the subdirectory holding the changeset files.
  static const _changesetsDirName = 'changesets';

  /// The extension of a changeset file.
  static const _changesetFileExtension = '.json';

  /// The name of the subdirectory holding the snapshot files.
  static const _snapshotsDirName = 'snapshots';

  /// The extension of a snapshot descriptor file.
  static const _snapshotDescriptorExtension = '.json';

  /// The extension of a snapshot bytes file.
  static const _snapshotBytesExtension = '.bin';

  /// The name of the file holding the id of the latest snapshot.
  static const _latestSnapshotMarkerFileName = 'LATEST';

  /// The name of the subdirectory holding the blob files.
  static const _blobsDirName = 'blobs';

  /// The suffix of a file still being written.
  static const _partialSuffix = '.part';

  /// The name of the file holding the history mark.
  static const _historyMarkFileName = 'history-mark';

  /// The directory this transport reads and writes `changesets/`, `snapshots/` and `blobs/` under.
  final Directory directory;

  // No network and no other process to watch for on the common case of a plain local directory;
  // a directory reached through a file-sync client only ever changes between app launches, which
  // every replica already re-reads on `readSince`/`fetchLatestSnapshot` at startup. A relay's
  // WebSocket route is what actually drives this stream once it exists.
  /// Emit nothing: a plain directory has no peer to push work.
  @override
  Stream<void> get newWorkStream => const Stream.empty();

  // Mirrors newWorkStream above: no peer, nothing to receive.
  /// Emit nothing: a plain directory has no peer to send frames.
  @override
  Stream<String> get presenceStream => const Stream.empty();

  /// Get the subdirectory holding the changeset files.
  Directory get _changesetsDir => Directory(p.join(directory.path, _changesetsDirName));

  /// Get the subdirectory holding the snapshot files.
  Directory get _snapshotsDir => Directory(p.join(directory.path, _snapshotsDirName));

  /// Get the subdirectory holding the blob files.
  Directory get _blobsDir => Directory(p.join(directory.path, _blobsDirName));

  /// Create a transport rooted at [directory]. Neither [directory] nor its two subdirectories
  /// need to exist yet — every method that writes creates what it needs first.
  OcptFolderRemoteStorage(this.directory);

  /// Write [envelope] to a new changeset file named after the next free sequence number.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) => _guarded(() async {
    final changesetsDir = _changesetsDir;
    await changesetsDir.create(recursive: true);

    final sequence = (await _highestSequenceNumber(changesetsDir)).next();
    final file = File(p.join(changesetsDir.path, _changesetFileName(sequence)));
    await file.writeAsString(jsonEncode(envelope.toJson()), flush: true);

    return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: sequence);
  });

  /// Read the changeset files whose sequence number is after [cursor], oldest first.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) => _guarded(() async {
    final changesetsDir = _changesetsDir;
    if (!changesetsDir.existsSync()) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: []);
    }

    final stored = <OcptStoredChangeset>[];
    for (final entry in await _sortedChangesetFiles(changesetsDir)) {
      final sequence = _sequenceNumberOfChangesetFile(entry);
      if (sequence == null || sequence <= cursor) {
        continue;
      }

      final json = jsonDecode(await entry.readAsString()) as Map<String, dynamic>;
      stored.add(
        OcptStoredChangeset(
          sequenceNumber: sequence,
          envelope: OcptChangesetEnvelope.fromJson(json),
        ),
      );
    }

    return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: stored);
  });

  /// Write the descriptor and the bytes of the snapshot, then point the latest marker at it.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) => _guarded<Object>(() async {
    final snapshotsDir = _snapshotsDir;
    await snapshotsDir.create(recursive: true);

    await File(p.join(snapshotsDir.path, '${descriptor.snapshotId}$_snapshotDescriptorExtension'))
        .writeAsString(jsonEncode(descriptor.toJson()), flush: true);
    await File(p.join(snapshotsDir.path, '${descriptor.snapshotId}$_snapshotBytesExtension'))
        .writeAsBytes(bytes, flush: true);
    await File(p.join(snapshotsDir.path, _latestSnapshotMarkerFileName))
        .writeAsString(descriptor.snapshotId, flush: true);
    await _deleteOtherSnapshots(snapshotsDir, keptId: descriptor.snapshotId);

    return const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
  });

  /// Rewrite the file of the changeset at `changeset.sequenceNumber`, keeping the date it was
  /// first written at.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> replaceChangeset(
    OcptStoredChangeset changeset, {
    required String replacedDigest,
  }) => _guarded<Object>(() async {
    final file = File(p.join(_changesetsDir.path, _changesetFileName(changeset.sequenceNumber)));
    if (!file.existsSync()) {
      return const ResultWithStatus(
        status: OcptRemoteStorageStatus.rejected,
        extraInfo: OcptSyncError(
          code: OcptSyncErrorCode.unknownChangeset,
          message: 'no changeset at that sequence number',
        ),
      );
    }

    final held = OcptChangesetEnvelope.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    );
    final envelope = changeset.envelope;
    if (held.changesetId != envelope.changesetId ||
        held.originDeviceId != envelope.originDeviceId) {
      return const ResultWithStatus(
        status: OcptRemoteStorageStatus.rejected,
        extraInfo: OcptSyncError(
          code: OcptSyncErrorCode.changesetMismatch,
          message: 'another changeset is at that sequence number',
        ),
      );
    }

    if (OcptChangesetReplacement.digestOf(held) != replacedDigest) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.outdated);
    }

    await _writeThenRename(
      file,
      jsonEncode(
        OcptChangesetEnvelope(
          changesetId: held.changesetId,
          originDeviceId: held.originDeviceId,
          lamport: envelope.lamport,
          createdAt: held.createdAt,
          payload: envelope.payload,
          protocolFormat: envelope.protocolFormat,
        ).toJson(),
      ),
    );

    return const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
  });

  /// Read the history mark file, or answer without value when there is none.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, String>> readHistoryMark() => _guarded(() async {
    final file = File(p.join(directory.path, _historyMarkFileName));

    return ResultWithStatus(
      status: OcptRemoteStorageStatus.ok,
      value: file.existsSync() ? await file.readAsString() : null,
    );
  });

  /// Write the history mark file, or delete it when [mark] is null.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> writeHistoryMark(String? mark) =>
      _guarded<Object>(() async {
        final file = File(p.join(directory.path, _historyMarkFileName));
        if (mark != null) {
          await directory.create(recursive: true);
          await _writeThenRename(file, mark);
        } else if (file.existsSync()) {
          await file.delete();
        }

        return const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
      });

  /// Read the snapshot the latest marker names, or answer without value when there is none.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() => _guarded(() async {
    final marker = File(p.join(_snapshotsDir.path, _latestSnapshotMarkerFileName));
    if (!marker.existsSync()) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
    }

    final snapshotId = (await marker.readAsString()).trim();
    final descriptorFile = File(
      p.join(_snapshotsDir.path, '$snapshotId$_snapshotDescriptorExtension'),
    );
    final bytesFile = File(p.join(_snapshotsDir.path, '$snapshotId$_snapshotBytesExtension'));
    if (!descriptorFile.existsSync() || !bytesFile.existsSync()) {
      return const ResultWithStatus(status: OcptRemoteStorageStatus.ok);
    }

    final descriptorJson = jsonDecode(await descriptorFile.readAsString()) as Map<String, dynamic>;
    final descriptor = OcptSnapshotDescriptor.fromJson(descriptorJson);
    final bytes = await bytesFile.readAsBytes();

    return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: (descriptor, bytes));
  });

  /// Write [bytes] as the blob [blobId], unless a file already holds it.
  ///
  /// A malformed id, or bytes that do not hash to it, are refused as a `malformed` sync error
  /// exactly as a relay refuses them.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) =>
      _guardedBlob<Object>(() async {
        if (!OcptBlobId.isValid(blobId) || sha256.convert(bytes).toString() != blobId) {
          return const ResultWithStatus(
            status: OcptBlobStatus.rejected,
            extraInfo: OcptSyncError(
              code: OcptSyncErrorCode.malformed,
              message: 'the bytes do not hash to the blob id they were sent under',
            ),
          );
        }

        final file = File(p.join(_blobsDir.path, blobId));
        if (!file.existsSync()) {
          await _blobsDir.create(recursive: true);
          final partial = File('${file.path}$_partialSuffix');
          await partial.writeAsBytes(bytes, flush: true);
          await partial.rename(file.path);
        }

        return const ResultWithStatus(status: OcptBlobStatus.ok);
      });

  /// Read the blob [blobId], or answer [OcptBlobStatus.unknownBlob] when no file holds it.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) =>
      _guardedBlob(() async {
        final file = _blobFile(blobId);
        if (file == null || !file.existsSync()) {
          return const ResultWithStatus(status: OcptBlobStatus.unknownBlob);
        }

        return ResultWithStatus(status: OcptBlobStatus.ok, value: await file.readAsBytes());
      });

  /// Tell whether a file holds the blob [blobId].
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) => _guardedBlob<Object>(
    () async {
      final file = _blobFile(blobId);

      return ResultWithStatus(
        status: file != null && file.existsSync() ? OcptBlobStatus.ok : OcptBlobStatus.unknownBlob,
      );
    },
  );

  /// List the ids of the blob files, ascending.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() => _guardedBlob(() async {
    final blobsDir = _blobsDir;
    final ids = <String>[];
    if (blobsDir.existsSync()) {
      await for (final entry in blobsDir.list()) {
        final name = p.basename(entry.path);
        if (entry is File && OcptBlobId.isValid(name)) {
          ids.add(name);
        }
      }
    }
    ids.sort();

    return ResultWithStatus(status: OcptBlobStatus.ok, value: ids);
  });

  /// Delete the file of the blob [blobId], when there is one.
  ///
  /// A malformed id is refused as a `malformed` sync error, as a relay refuses it.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId) =>
      _guardedBlob<Object>(() async {
        final file = _blobFile(blobId);
        if (file == null) {
          return const ResultWithStatus(
            status: OcptBlobStatus.rejected,
            extraInfo: OcptSyncError(code: OcptSyncErrorCode.malformed, message: 'bad blob id'),
          );
        }
        if (file.existsSync()) {
          await file.delete();
        }

        return const ResultWithStatus(status: OcptBlobStatus.ok);
      });

  // A plain directory has no live peer to reach — sharing it is always through a file-sync client
  // that only converges between launches, never a socket a presence heartbeat could ride. The call
  // is accepted and dropped rather than refused: a caller of the shared `OcptRemoteStorage` seam
  // never has to special-case this transport.
  /// Drop [opaquePayload]: a plain directory has no peer to reach.
  @override
  void sendPresence(String opaquePayload) {}

  /// Run [call], answering [OcptRemoteStorageStatus.unreachable] with the failure it caught when
  /// it throws anything at all: the file system and `dart:convert` are third-party boundaries, and
  /// a directory that cannot be read is the same thing to a caller as a relay that cannot be heard.
  Future<ResultWithStatus<OcptRemoteStorageStatus, T>> _guarded<T>(
    Future<ResultWithStatus<OcptRemoteStorageStatus, T>> Function() call,
  ) async {
    ResultWithStatus<OcptRemoteStorageStatus, T> result;
    try {
      result = await call();
    } catch (error, stackTrace) {
      result = ResultWithStatus(
        status: OcptRemoteStorageStatus.unreachable,
        extraInfo: OcptSyncTransportFailure(error: error, stackTrace: stackTrace),
      );
    }

    return result;
  }

  /// Write [content] to [file] under a temporary name and rename it over, so that a reader never
  /// meets half of it.
  Future<void> _writeThenRename(File file, String content) async {
    final partial = File('${file.path}$_partialSuffix');
    await partial.writeAsString(content, flush: true);
    await partial.rename(file.path);
  }

  /// Delete every snapshot file of [snapshotsDir] but the marker and the pair of [keptId].
  Future<void> _deleteOtherSnapshots(Directory snapshotsDir, {required String keptId}) async {
    final kept = {
      _latestSnapshotMarkerFileName,
      '$keptId$_snapshotDescriptorExtension',
      '$keptId$_snapshotBytesExtension',
    };
    for (final entry in await snapshotsDir.list().toList()) {
      if (entry is File && !kept.contains(p.basename(entry.path))) {
        await entry.delete();
      }
    }
  }

  /// Get the file of the blob [blobId], or null when [blobId] is no blob id, so that a path never
  /// is built from text that may climb out of the folder.
  File? _blobFile(String blobId) =>
      OcptBlobId.isValid(blobId) ? File(p.join(_blobsDir.path, blobId)) : null;

  /// Run [call], answering [OcptBlobStatus.unreachable] with the failure it caught when it throws
  /// anything at all, as [_guarded] does for the other calls.
  Future<ResultWithStatus<OcptBlobStatus, T>> _guardedBlob<T>(
    Future<ResultWithStatus<OcptBlobStatus, T>> Function() call,
  ) async {
    ResultWithStatus<OcptBlobStatus, T> result;
    try {
      result = await call();
    } catch (error, stackTrace) {
      result = ResultWithStatus(
        status: OcptBlobStatus.unreachable,
        extraInfo: OcptSyncTransportFailure(error: error, stackTrace: stackTrace),
      );
    }

    return result;
  }

  /// Get the highest sequence number already written under [changesetsDir], or
  /// [OcptSequenceNumber.zero] when it holds none — so that [append] always has a value to call
  /// `next()` on.
  Future<OcptSequenceNumber> _highestSequenceNumber(Directory changesetsDir) async {
    var highest = OcptSequenceNumber.zero;
    for (final entry in await _sortedChangesetFiles(changesetsDir)) {
      final sequence = _sequenceNumberOfChangesetFile(entry);
      if (sequence != null && sequence > highest) {
        highest = sequence;
      }
    }

    return highest;
  }

  /// Get every changeset file directly under [changesetsDir], sorted by name — which, given
  /// [_changesetFileName]'s fixed-width zero-padding, is the same order as by sequence number.
  Future<List<File>> _sortedChangesetFiles(Directory changesetsDir) async {
    final entries = await changesetsDir
        .list()
        .where((entry) => entry is File && p.extension(entry.path) == _changesetFileExtension)
        .cast<File>()
        .toList();
    entries.sort((a, b) => a.path.compareTo(b.path));

    return entries;
  }

  /// Get the file name a changeset at [sequence] is written under.
  String _changesetFileName(OcptSequenceNumber sequence) =>
      '${sequence.value.toString().padLeft(_sequenceNumberWidth, '0')}$_changesetFileExtension';

  /// Get the sequence number [file]'s own name encodes, or null when it does not parse as one —
  /// which
  /// a well-formed transport directory never produces, but a hand-edited or foreign one might.
  OcptSequenceNumber? _sequenceNumberOfChangesetFile(File file) {
    final value = int.tryParse(p.basenameWithoutExtension(file.path));

    return value == null ? null : OcptSequenceNumber(value);
  }
}
