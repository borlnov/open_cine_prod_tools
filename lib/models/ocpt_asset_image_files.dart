// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';

/// Where the files of the picture an `assets` row names sit on this device, and whether they were
/// there when the row was read.
///
/// The row names either a picture the app owns, with its thumbnail beside it, or a picture
/// referenced by an absolute path, which has no thumbnail (see [ocptAssetLocalPathOf]). A file may
/// be missing from either: it has not arrived from another device yet, or it was moved. The disk is
/// asked once, when the row is read, so that reading it again after a file arrived gives a value
/// that differs, and the picture appears.
class OcptAssetImageFiles extends Equatable {
  /// The path of the image on this device.
  final String imagePath;

  /// The path of the thumbnail on this device, or null for a referenced picture.
  final String? thumbnailPath;

  /// Whether the file at [imagePath] was there.
  final bool isImageOnDevice;

  /// Whether the file at [thumbnailPath] was there; false while there is no thumbnail to have.
  final bool isThumbnailOnDevice;

  /// Get the file to draw large: the image, or else the thumbnail, or null when neither is here.
  String? get largePath =>
      isImageOnDevice ? imagePath : (isThumbnailOnDevice ? thumbnailPath : null);

  /// Get the file to draw in a small frame: the thumbnail, or else the image, or null when neither
  /// is here.
  String? get smallPath =>
      isThumbnailOnDevice ? thumbnailPath : (isImageOnDevice ? imagePath : null);

  /// Class constructor
  const OcptAssetImageFiles({
    required this.imagePath,
    required this.thumbnailPath,
    required this.isImageOnDevice,
    required this.isThumbnailOnDevice,
  });

  /// Build the files of the picture the `assets` row of path [path] names, for the project file
  /// [projectFilePath], asking the disk which of them are there. [imagePath] is what the access to
  /// the files of the project answers for that row; when it is empty, nothing is asked.
  factory OcptAssetImageFiles.read({
    required String projectFilePath,
    required String path,
    required String imagePath,
  }) {
    final thumbnailPath = ocptIsOwnedAssetPath(path)
        ? ocptAssetLocalPathOf(projectFilePath, ocptOwnedImageThumbnailPathOf(path))
        : null;

    return OcptAssetImageFiles(
      imagePath: imagePath,
      thumbnailPath: thumbnailPath,
      isImageOnDevice: imagePath.isNotEmpty && File(imagePath).existsSync(),
      isThumbnailOnDevice: thumbnailPath != null && File(thumbnailPath).existsSync(),
    );
  }

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [imagePath, thumbnailPath, isImageOnDevice, isThumbnailOnDevice];
}
