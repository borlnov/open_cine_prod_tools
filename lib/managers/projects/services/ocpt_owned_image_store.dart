// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_file_digest.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:path/path.dart' as p;

/// Writes and reads the files of an owned asset (an image with its thumbnail, or a document) beside
/// the project: the one place that puts a file the app owns on the disk. A path that names no owned
/// file ([ocptIsOwnedAssetPath]) is neither read nor written, whoever asks.
///
/// A file is written **once and never modified** (`docs/adr/0039-owned-photos-next-to-the-
/// project.md`): its name holds a digest of its bytes, so a second write of the same content is the
/// same file, and removing an image or a document from the project only buries its row. The one
/// deletions are [takeBack], of files just written that no row came to name, and
/// [removeFolderOf], of the files of an erased person.
class OcptOwnedImageStore {
  /// The ending of the name a file is written under before it takes its own.
  static const _partialSuffix = '.part';

  /// Class constructor
  const OcptOwnedImageStore();

  /// Write [image]'s file at [imagePath] and its thumbnail beside it, both relative to the project
  /// file [projectFilePath], and create the folder they sit in. A file that is already there is
  /// left alone.
  ///
  /// Each file is written under a temporary name and renamed, so a crash never leaves half of a
  /// file under the final name. Raise a [FileSystemException] when [imagePath] names no owned file.
  Future<void> write({
    required String projectFilePath,
    required String imagePath,
    required OcptEncodedImage image,
  }) async {
    if (!ocptIsOwnedAssetPath(imagePath)) {
      throw const FileSystemException('Not the path of an owned file');
    }

    await _writeOnce(ocptAssetLocalPathOf(projectFilePath, imagePath), image.imageBytes);
    await _writeOnce(
      ocptAssetLocalPathOf(projectFilePath, ocptOwnedImageThumbnailPathOf(imagePath)),
      image.thumbnailBytes,
    );
  }

  /// Write the [bytes] of a document at [documentPath], relative to the project file
  /// [projectFilePath], and create the folder it sits in, as [write] does an image.
  ///
  /// Raise a [FileSystemException] when [documentPath] names no owned file.
  Future<void> writeDocument({
    required String projectFilePath,
    required String documentPath,
    required Uint8List bytes,
  }) async {
    if (!ocptIsOwnedAssetPath(documentPath)) {
      throw const FileSystemException('Not the path of an owned file');
    }

    await _writeOnce(ocptAssetLocalPathOf(projectFilePath, documentPath), bytes);
  }

  /// Write the [bytes] a relay sent as the file at [relativePath] of the project file
  /// [projectFilePath], **only when they hash to [digest]**, and answer whether they were kept.
  ///
  /// A file already there is left alone and counts as kept. A download that does not match its
  /// digest, or whose [relativePath] names no owned file, is dropped, so that a file under a name
  /// is always the file that name stands for. The write is the same as an added image's: a
  /// temporary name, then a rename.
  Future<bool> writeDownloaded({
    required String projectFilePath,
    required String relativePath,
    required Uint8List bytes,
    required String digest,
  }) async {
    if (!ocptIsOwnedAssetPath(relativePath) || await ocptFileDigestOf(bytes) != digest) {
      return false;
    }

    await _writeOnce(ocptAssetLocalPathOf(projectFilePath, relativePath), bytes);

    return true;
  }

  /// Run [write], which puts the file at [relativePath] of the project file [projectFilePath], a
  /// new one, beside it, then [name], which writes the row naming it, and answer what [name]
  /// answered. The file and its thumbnail are taken back when [name] answers null, or when either
  /// step fails.
  Future<T?> keepIfNamed<T extends Object>({
    required String projectFilePath,
    required String relativePath,
    required Future<void> Function() write,
    required Future<T?> Function() name,
  }) async {
    T? named;
    try {
      await write();
      named = await name();
    } finally {
      if (named == null) {
        await takeBack(
          projectFilePath: projectFilePath,
          relativePaths: [relativePath, ocptOwnedImageThumbnailPathOf(relativePath)],
        );
      }
    }

    return named;
  }

  /// Delete the owned files at [relativePaths] of the project file [projectFilePath], which the
  /// caller has just written and no row ends up naming, and the folder of their asset when that
  /// leaves it empty. A file that cannot be deleted stays: nothing refers to it.
  Future<void> takeBack({
    required String projectFilePath,
    required List<String> relativePaths,
  }) async {
    for (final relativePath in relativePaths.where(ocptIsOwnedAssetPath)) {
      await _deleteWithEmptyFolder(File(ocptAssetLocalPathOf(projectFilePath, relativePath)));
    }
  }

  /// Delete the owned files of the folder of the asset [assetId] beside the project file
  /// [projectFilePath], then the folder when that leaves it empty, and answer whether a file was
  /// deleted.
  ///
  /// Only a file whose name makes an owned path there is deleted, or one still being written under
  /// such a name. A symbolic link, the folder's or one inside it, is neither followed nor removed.
  /// What the disk refuses stays, for the next call.
  bool removeFolderOf({required String projectFilePath, required String assetId}) {
    final folder = ocptOwnedAssetFolderOfId(assetId);
    final path = folder == null ? null : ocptOwnedAssetFolderLocalPathOf(projectFilePath, folder);
    if (path == null ||
        FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.directory) {
      return false;
    }

    var hasRemoved = false;
    try {
      final directory = Directory(path);
      // Without following links, a link is neither a File nor a Directory here.
      for (final entry in directory.listSync(followLinks: false)) {
        if (entry is! File || !_isOwnedName(folder!, p.basename(entry.path))) {
          continue;
        }
        // One held by another program stays, and the others still go.
        try {
          deleteFile(entry);
          hasRemoved = true;
        } on FileSystemException {
          // Deleted by a later call.
        }
      }
      if (directory.listSync(followLinks: false).isEmpty) {
        directory.deleteSync();
      }
    } on FileSystemException {
      // What stays is deleted by a later call.
    }

    return hasRemoved;
  }

  /// Delete [file] from the disk, what a test replaces to play a file it cannot delete.
  @visibleForTesting
  void deleteFile(File file) => file.deleteSync();

  /// Tell whether the owned file at [relativePath] of the project file [projectFilePath] is on
  /// this device.
  bool holds({required String projectFilePath, required String relativePath}) =>
      ocptIsOwnedAssetPath(relativePath) &&
      File(ocptAssetLocalPathOf(projectFilePath, relativePath)).existsSync();

  /// Read the owned file at [relativePath] of the project file [projectFilePath], or answer null
  /// when it is not on this device or [relativePath] names no owned file.
  Future<Uint8List?> read({required String projectFilePath, required String relativePath}) async =>
      holds(projectFilePath: projectFilePath, relativePath: relativePath)
      ? File(ocptAssetLocalPathOf(projectFilePath, relativePath)).readAsBytes()
      : null;

  /// Tell whether [name] in the folder [folder] is the name of an owned file, or of one still
  /// being written.
  bool _isOwnedName(String folder, String name) {
    final written = name.endsWith(_partialSuffix)
        ? name.substring(0, name.length - _partialSuffix.length)
        : name;

    return ocptIsOwnedAssetPath('$folder/$written');
  }

  /// Write [bytes] at [target] unless a file is already there.
  Future<void> _writeOnce(String target, List<int> bytes) async {
    final file = File(target);
    if (file.existsSync()) {
      return;
    }

    await file.parent.create(recursive: true);
    final partial = File('$target$_partialSuffix');
    var isWritten = false;
    try {
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(target);
      isWritten = true;
    } finally {
      // Nothing half written is left to take room.
      if (!isWritten && partial.existsSync()) {
        await partial.delete();
      }
    }
  }

  /// Delete [file] when it is there, then its folder when that is left empty, leaving either where
  /// the disk refuses.
  Future<void> _deleteWithEmptyFolder(File file) async {
    try {
      if (file.existsSync()) {
        await file.delete();
      }
      if (file.parent.existsSync() && file.parent.listSync().isEmpty) {
        await file.parent.delete();
      }
    } on FileSystemException {
      // Nothing refers to what stays.
    }
  }
}
