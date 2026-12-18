// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_encoder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';

/// Writes the two files of an on-set photo beside the project: the one place that puts a file the
/// app owns on the disk.
///
/// A photo is written **once and never modified or deleted** (`docs/adr/0039-owned-photos-next-to-
/// the-project.md`): the name of the file holds a digest of its bytes, so a second write of the
/// same photo is the same file, and removing a photo from the project only buries its row.
class OcptOnSetPhotoStore {
  /// Class constructor
  const OcptOnSetPhotoStore();

  /// Write [photo]'s image at [imagePath] and its thumbnail beside it, both relative to the project
  /// file [projectFilePath], and create the folder they sit in. A file that is already there is
  /// left alone.
  ///
  /// Each file is written under a temporary name and renamed, so a crash never leaves half of a
  /// file under the final name.
  Future<void> write({
    required String projectFilePath,
    required String imagePath,
    required OcptOnSetEncodedPhoto photo,
  }) async {
    await _writeOnce(ocptAssetLocalPathOf(projectFilePath, imagePath), photo.imageBytes);
    await _writeOnce(
      ocptAssetLocalPathOf(projectFilePath, ocptOnSetPhotoThumbnailPathOf(imagePath)),
      photo.thumbnailBytes,
    );
  }

  /// Write the [bytes] a relay sent as the file at [relativePath] of the project file
  /// [projectFilePath], **only when they hash to [digest]**, and answer whether they were kept.
  ///
  /// A file already there is left alone and counts as kept, and a download that does not match its
  /// digest is dropped, so that a file under a name is always the file that name stands for. The
  /// write is the same as an added photo's: a temporary name, then a rename.
  Future<bool> writeDownloaded({
    required String projectFilePath,
    required String relativePath,
    required Uint8List bytes,
    required String digest,
  }) async {
    if (sha256.convert(bytes).toString() != digest) {
      return false;
    }

    await _writeOnce(ocptAssetLocalPathOf(projectFilePath, relativePath), bytes);

    return true;
  }

  /// Write [bytes] at [target] unless a file is already there.
  Future<void> _writeOnce(String target, List<int> bytes) async {
    final file = File(target);
    if (file.existsSync()) {
      return;
    }

    await file.parent.create(recursive: true);
    final partial = File('$target.part');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(target);
  }
}
