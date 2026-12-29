// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart' show setEquals;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erased_files_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_fetch_ahead.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

/// What the transfers of one project do with the files of erased people
/// ([OcptErasedFilesService]).
///
/// From the moment an erasure is in the project, written here or received, their files leave this
/// device. They leave the relay once this device has pulled what it was missing, so that a row it
/// has not heard of yet is not robbed of its blob; a blob a row to keep holds too stays, and is
/// sent again when the relay lacks it. Every catch-up then deletes whatever its listing shows of
/// them ([deleteListed]), so that a relay that could not be reached, one that deletes nothing and a
/// device that sends a file again are all answered at the next one. Nothing is noted as done once
/// for all, and nothing is asked of the relay when nothing erased is listed.
class OcptAssetErasurePass {
  /// The logger the failures are written to.
  final MixinActLogger logger;

  /// The project's writable file.
  final OcptProjectDatabase database;

  /// The path of the project file.
  final String projectFilePath;

  /// The transport the blobs are deleted through.
  final OcptRemoteStorage storage;

  /// What tells what is erased and removes the files from this device.
  final OcptErasedFilesService erasedFiles;

  /// What tells whether a file is on this device.
  final OcptOwnedImageStore store;

  /// Called when files were removed from this device, or null.
  final Future<void> Function()? onFilesRemoved;

  /// Tell whether the relay may be asked: it carries files, and this device has pulled what it was
  /// missing.
  final bool Function() canUseRelay;

  /// Have each file sent as the blob of its digest, a few at a time and a document among the
  /// documents, without waiting for them: a removal of files never waits for a line.
  final void Function(List<({String digest, String path, bool isDocument})> files) upload;

  /// The removals of files from this device under way, which [stop] waits for. The calls to the
  /// relay are not waited for: a project closes without them.
  final Set<Future<void>> _removals = {};

  /// The subscription to the writes an erasure makes.
  StreamSubscription<Object?>? _subscription;

  /// Whether [start] has run and [stop] has not been called since.
  bool _isRunning = false;

  /// Whether a pass is running.
  bool _isPassing = false;

  /// Whether the project moved while a pass ran, which one more pass answers.
  bool _isQueued = false;

  /// The digests to delete that the last listing answered for, to ask the relay nothing while they
  /// and [_handledShared] stay the same. A catch-up deletes whatever they are.
  Set<String> _handledErased = const {};

  /// The shared digests that the last listing answered for.
  Set<String> _handledShared = const {};

  /// Class constructor
  OcptAssetErasurePass({
    required this.logger,
    required this.database,
    required this.projectFilePath,
    required this.storage,
    required this.erasedFiles,
    required this.store,
    required this.onFilesRemoved,
    required this.canUseRelay,
    required this.upload,
  });

  /// Run a pass now, and one after each write an erasure makes.
  void start() {
    _isRunning = true;
    _subscription = database
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            database.ocptAssetsTable,
            database.ocptPersonErasuresTable,
            database.ocptLocalErasuresTable,
          ]),
        )
        .listen((_) => unawaited(_run()));
    unawaited(_run());
  }

  /// Stop, once the files being removed from this device are.
  Future<void> stop() async {
    _isRunning = false;
    await _subscription?.cancel();
    _subscription = null;
    await Future.wait(_removals.toList());
  }

  /// Delete from the relay the erased blobs among [onRelay], what a listing of it showed, and
  /// answer those it did.
  Future<Set<String>> deleteListed(Set<String> onRelay) async {
    final erased = await _loadDigests();

    return erased == null ? const {} : _delete(erased.toErase.intersection(onRelay));
  }

  /// Delete the blob [digest], just sent, when it is erased by now.
  Future<void> deleteIfErased(String digest) async {
    final erased = await _loadDigests();
    if (erased != null && erased.toErase.contains(digest)) {
      await _delete({digest});
    }
  }

  /// Run a pass, or ask for one more after the pass running.
  Future<void> _run() async {
    if (_isPassing) {
      _isQueued = true;
      return;
    }
    _isPassing = true;
    try {
      do {
        _isQueued = false;
        await _passOnce();
      } while (_isQueued && _isRunning);
    } catch (error, stackTrace) {
      logger.w(
        'The files of erased people could not be seen to: ${error.runtimeType}',
        null,
        stackTrace,
      );
    } finally {
      _isPassing = false;
    }
  }

  /// Remove the files of erased people from this device, then, when what is erased or shared
  /// moved since the relay last answered, from the relay.
  Future<void> _passOnce() async {
    if (!_isRunning) {
      return;
    }
    final removal = _removeHere();
    _removals.add(removal);
    try {
      await removal;
    } finally {
      _removals.remove(removal);
    }

    final erased = await _loadDigests();
    if (erased == null || !_isRunning || !canUseRelay()) {
      return;
    }
    if (setEquals(erased.toErase, _handledErased) && setEquals(erased.shared, _handledShared)) {
      return;
    }
    if (erased.toErase.isEmpty && erased.shared.isEmpty) {
      _markHandled(erased);
      return;
    }

    final listed = await storage.listBlobs();
    final ids = listed.value;
    if (!listed.status.isSuccess || ids == null || !_isRunning) {
      return;
    }
    // Only now: a listing that failed is asked again at the next write.
    _markHandled(erased);
    final onRelay = ids.toSet();
    await _delete(erased.toErase.intersection(onRelay));
    await _sendShared(erased.shared.difference(onRelay));
  }

  /// Keep that the relay answered for [erased].
  void _markHandled(OcptErasedDigests erased) {
    _handledErased = erased.toErase;
    _handledShared = erased.shared;
  }

  /// Remove the files of erased people from this device.
  Future<void> _removeHere() async {
    final swept = await erasedFiles.sweep(database: database, projectFilePath: projectFilePath);
    if (!swept.isError && (swept.value ?? false)) {
      await onFilesRemoved?.call();
    }
  }

  /// Send again the blobs [digests], each shared with a row to keep, from a file of one here.
  Future<void> _sendShared(Set<String> digests) async {
    if (digests.isEmpty) {
      return;
    }
    final held = <String, ({String path, bool isDocument})>{};
    for (final files in await OcptAssetTransferOps.loadOwnedFiles(database)) {
      for (final (digest, path, isDocument) in [
        (files.thumbnailDigest, files.thumbnailPath, false),
        (files.imageDigest, files.imagePath, ocptIsDocumentAssetKind(files.kind)),
      ]) {
        if (digest != null && store.holds(projectFilePath: projectFilePath, relativePath: path)) {
          held[digest] = (path: path, isDocument: isDocument);
        }
      }
    }
    upload([
      for (final digest in digests)
        if (held[digest] case final file?)
          (digest: digest, path: file.path, isDocument: file.isDocument),
    ]);
  }

  /// Get the digests of the files to erase, or null when they cannot be read.
  Future<OcptErasedDigests?> _loadDigests() async {
    final loaded = await erasedFiles.loadDigests(database: database);
    if (loaded.isError) {
      return null;
    }

    return loaded.value;
  }

  /// Ask the relay to delete the blobs [digests], and answer those it did. One it cannot take now
  /// ends the pass, and so does a relay that deletes nothing, which goes on carrying files.
  Future<Set<String>> _delete(Set<String> digests) async {
    final deleted = <String>{};
    for (final digest in digests) {
      if (!canUseRelay()) {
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
}
