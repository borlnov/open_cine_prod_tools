// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:path/path.dart' as p;

/// The folder, beside the `.ocpt`, under which the files the app owns are written, one folder per
/// asset.
const ocptOwnedAssetsFolderName = 'assets';

/// The extension the files of an on-set photo are written with.
const ocptOnSetPhotoExtension = '.jpg';

/// The ending that tells a thumbnail from the image it is the sibling of.
const ocptOnSetPhotoThumbnailSuffix = '.thumb.jpg';

/// How many characters of the digest of an image the name of its file keeps.
const ocptOnSetPhotoShortDigestLength = 16;

/// Resolve the file an `assets.path` names on this machine.
///
/// An **absolute** path is a referenced file (a headshot, a scouting photo, a receipt): it is
/// returned as it is, since it was recorded on a machine and is the user's own. A **relative**
/// path is a file the app owns, written next to the project, and is resolved against the folder of
/// the project file [projectFilePath], whatever separator it was recorded with. An empty path
/// names nothing and is returned as it is.
///
/// This is the one place that decides which of the two a path is.
String ocptAssetLocalPathOf(String projectFilePath, String path) {
  if (path.isEmpty || p.isAbsolute(path) || p.windows.isAbsolute(path)) {
    return path;
  }

  return p.joinAll([p.dirname(projectFilePath), ...p.posix.split(path.replaceAll(r'\', '/'))]);
}

/// Tell whether [path] names a file the app owns beside the project, which a relative path does,
/// rather than one referenced by an absolute path.
bool ocptIsOwnedAssetPath(String path) =>
    path.isNotEmpty && !p.isAbsolute(path) && !p.windows.isAbsolute(path);

/// Get the path, relative to the project file and written with `/`, of the image of the on-set
/// photo [assetId] whose bytes have the SHA-256 [contentDigest]: `assets/{assetId}/{short
/// digest}.jpg`.
String ocptOnSetPhotoRelativePath({required String assetId, required String contentDigest}) {
  final short = contentDigest.length > ocptOnSetPhotoShortDigestLength
      ? contentDigest.substring(0, ocptOnSetPhotoShortDigestLength)
      : contentDigest;

  return '$ocptOwnedAssetsFolderName/$assetId/$short$ocptOnSetPhotoExtension';
}

/// Get the path of the thumbnail sitting beside the image [imagePath] (`….jpg` gives
/// `….thumb.jpg`).
String ocptOnSetPhotoThumbnailPathOf(String imagePath) {
  if (imagePath.endsWith(ocptOnSetPhotoExtension)) {
    return '${imagePath.substring(0, imagePath.length - ocptOnSetPhotoExtension.length)}'
        '$ocptOnSetPhotoThumbnailSuffix';
  }

  return '$imagePath$ocptOnSetPhotoThumbnailSuffix';
}
