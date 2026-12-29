// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';

/// What a new owned asset holds: a reduced picture or a document, with what its `assets` row says
/// of it and the way its files are written.
sealed class OcptOwnedFileContent {
  /// Get the SHA-256 of the file the row names.
  String get contentDigest;

  /// Get the SHA-256 of the thumbnail, or null when the content has none.
  String? get thumbnailDigest;

  /// Get the size in bytes of the file the row names.
  int get byteLength;

  /// Class constructor
  const OcptOwnedFileContent();

  /// Get the path of the file of the asset [assetId], relative to the project file.
  String relativePathOf(String assetId);

  /// Write the files of this content at [relativePath], one [relativePathOf] answered, beside the
  /// project file [projectFilePath].
  Future<void> write({
    required OcptOwnedImageStore store,
    required String projectFilePath,
    required String relativePath,
  });
}

/// A reduced picture, written with its thumbnail beside it.
final class OcptOwnedPictureContent extends OcptOwnedFileContent {
  /// The picture.
  final OcptEncodedImage image;

  /// Get the SHA-256 of the image.
  @override
  String get contentDigest => image.contentDigest;

  /// Get the SHA-256 of the thumbnail.
  @override
  String? get thumbnailDigest => image.thumbnailDigest;

  /// Get the size of the image.
  @override
  int get byteLength => image.byteLength;

  /// Class constructor
  const OcptOwnedPictureContent(this.image);

  /// Get the path of the image of the asset [assetId].
  @override
  String relativePathOf(String assetId) =>
      ocptOwnedImageRelativePath(assetId: assetId, contentDigest: contentDigest);

  /// Write the image and its thumbnail.
  @override
  Future<void> write({
    required OcptOwnedImageStore store,
    required String projectFilePath,
    required String relativePath,
  }) => store.write(projectFilePath: projectFilePath, imagePath: relativePath, image: image);
}

/// A document, written as it was picked, with no thumbnail.
final class OcptOwnedDocumentContent extends OcptOwnedFileContent {
  /// The document.
  final OcptOwnedDocument document;

  /// Get the SHA-256 of the file.
  @override
  String get contentDigest => document.contentDigest;

  /// Get null: a document has no thumbnail.
  @override
  String? get thumbnailDigest => null;

  /// Get the size of the file.
  @override
  int get byteLength => document.byteLength;

  /// Class constructor
  const OcptOwnedDocumentContent(this.document);

  /// Get the path of the document of the asset [assetId].
  @override
  String relativePathOf(String assetId) => ocptOwnedDocumentRelativePath(
    assetId: assetId,
    contentDigest: contentDigest,
    extension: document.extension,
  );

  /// Write the file.
  @override
  Future<void> write({
    required OcptOwnedImageStore store,
    required String projectFilePath,
    required String relativePath,
  }) => store.writeDocument(
    projectFilePath: projectFilePath,
    documentPath: relativePath,
    bytes: document.bytes,
  );
}
