// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// The files of one owned asset, as its row names them: where they sit beside the project and the
/// digests they are told apart by on a relay.
class OcptOwnedAssetFiles extends Equatable {
  /// The id of the asset.
  final String assetId;

  /// The path of the image relative to the project file.
  final String imagePath;

  /// The path of the thumbnail relative to the project file.
  final String thumbnailPath;

  /// The SHA-256 of the image, which is the id of its blob.
  final String imageDigest;

  /// The SHA-256 of the thumbnail, which is the id of its blob, or null when the row names none.
  final String? thumbnailDigest;

  /// Class constructor
  const OcptOwnedAssetFiles({
    required this.assetId,
    required this.imagePath,
    required this.thumbnailPath,
    required this.imageDigest,
    required this.thumbnailDigest,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [assetId, imagePath, thumbnailPath, imageDigest, thumbnailDigest];
}
