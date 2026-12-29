// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:path/path.dart' as p;

/// The folder, beside the `.ocpt`, under which the files the app owns are written, one folder per
/// asset.
const ocptOwnedAssetsFolderName = 'assets';

/// The extension the files of an owned image are written with.
const ocptOwnedImageExtension = '.jpg';

/// The ending that tells a thumbnail from the image it is the sibling of.
const ocptOwnedImageThumbnailSuffix = '.thumb.jpg';

/// How many characters of the digest of an image the name of its file keeps.
const ocptOwnedImageShortDigestLength = 16;

/// The characters no name of an owned file or folder may hold: the separators, the ones Windows
/// refuses (the colon among them, which there also opens a drive or a stream) and the control ones.
final _ocptForbiddenNameCharacters = RegExp(r'[<>:"/\\|?*\x00-\x1F\x7F]');

/// The names Windows opens as a device rather than as a file, whatever follows their first dot.
final _ocptDeviceName = RegExp(
  r'^(con|prn|aux|nul|com[0-9]|lpt[0-9]) *(\.|$)',
  caseSensitive: false,
);

/// Resolve the file an `assets.path` names on this machine.
///
/// An **absolute** path is a referenced file (a headshot, a scouting photo, a receipt): it is
/// returned as it is, since it was recorded on a machine and is the user's own. A **relative**
/// path is a file the app owns ([ocptIsOwnedAssetPath]), written next to the project, and is
/// resolved against the folder of the project file [projectFilePath], whatever separator it was
/// recorded with. Any other path, the empty one among them, names nothing and answers the empty
/// path, which is a missing file: a row comes from another device and may say anything.
///
/// This is the one place that decides which of the two a path is.
String ocptAssetLocalPathOf(String projectFilePath, String path) {
  if (ocptIsReferencedAssetPath(path)) {
    return path;
  }

  final segments = _ownedSegmentsOf(path);

  return segments == null ? '' : p.joinAll([p.dirname(projectFilePath), ...segments]);
}

/// Tell whether [path] names a file of the user's by an absolute path, of this system or of
/// Windows.
bool ocptIsReferencedAssetPath(String path) => p.isAbsolute(path) || p.windows.isAbsolute(path);

/// Tell whether [path] names a file the app owns beside the project: exactly
/// `assets/<folder>/<name>.<extension>`, the extension being one of [ocptDocumentFileExtensions]
/// in lowercase, written with either separator, so that it cannot lead anywhere else. Every read,
/// write, send and deletion of an owned file asks this first.
bool ocptIsOwnedAssetPath(String path) => _ownedSegmentsOf(path) != null;

/// Get the folder, relative to the project file and written with `/`, of the owned asset
/// [assetId], or null when the id cannot name a folder of its own inside the `assets` one.
String? ocptOwnedAssetFolderOfId(String assetId) =>
    _isPlainName(assetId) ? '$ocptOwnedAssetsFolderName/$assetId' : null;

/// Get the folder, relative to the project file and written with `/`, that the owned file [path]
/// sits in, or null when [path] names no owned file.
String? ocptOwnedAssetFolderOfPath(String path) {
  final segments = _ownedSegmentsOf(path);

  return segments == null ? null : '${segments[0]}/${segments[1]}';
}

/// Get the folder on this machine of [folder], one [ocptOwnedAssetFolderOfPath] answered, beside
/// the project file [projectFilePath], or null when [folder] is no such folder: what a deletion
/// asks, so that it never removes anything else.
String? ocptOwnedAssetFolderLocalPathOf(String projectFilePath, String folder) {
  final segments = folder.split('/');
  if (segments.length != 2 ||
      segments.first != ocptOwnedAssetsFolderName ||
      !_isPlainName(segments.last)) {
    return null;
  }

  return p.joinAll([p.dirname(projectFilePath), ...segments]);
}

/// Get the three segments of the owned file [path], or null when it is not one.
List<String>? _ownedSegmentsOf(String path) {
  final segments = path.replaceAll(r'\', '/').split('/');
  final isOwned =
      segments.length == 3 &&
      segments.first == ocptOwnedAssetsFolderName &&
      _isPlainName(segments[1]) &&
      _isPlainName(segments.last) &&
      _hasOwnedExtension(segments.last);

  return isOwned ? segments : null;
}

/// Tell whether [name] ends with the extension of an owned file, with a name before it.
bool _hasOwnedExtension(String name) => ocptDocumentFileExtensions.any(
  (extension) => name.length > extension.length + 1 && name.endsWith('.$extension'),
);

/// Tell whether [name] is the name of one file or folder, the same on every system: not empty,
/// not `.` nor `..`, with no character a path or Windows reads otherwise, not ending with a dot or
/// a space, which Windows drops, and no device name.
bool _isPlainName(String name) =>
    name.isNotEmpty &&
    !_ocptForbiddenNameCharacters.hasMatch(name) &&
    !name.endsWith('.') &&
    !name.endsWith(' ') &&
    !_ocptDeviceName.hasMatch(name);

/// Get the path, relative to the project file and written with `/`, of the image of the owned
/// asset [assetId] whose bytes have the SHA-256 [contentDigest]: `assets/{assetId}/{short
/// digest}.jpg`.
String ocptOwnedImageRelativePath({required String assetId, required String contentDigest}) =>
    '${_ownedStemOf(assetId: assetId, contentDigest: contentDigest)}$ocptOwnedImageExtension';

/// Get the path, relative to the project file and written with `/`, of the document of the owned
/// asset [assetId] whose bytes have the SHA-256 [contentDigest] and whose lowercase [extension],
/// without its dot, is one of [ocptDocumentFileExtensions]: `assets/{assetId}/{short
/// digest}.{extension}`.
String ocptOwnedDocumentRelativePath({
  required String assetId,
  required String contentDigest,
  required String extension,
}) => '${_ownedStemOf(assetId: assetId, contentDigest: contentDigest)}.$extension';

/// Get the path of an owned file of the asset [assetId] without its extension.
String _ownedStemOf({required String assetId, required String contentDigest}) {
  final short = contentDigest.length > ocptOwnedImageShortDigestLength
      ? contentDigest.substring(0, ocptOwnedImageShortDigestLength)
      : contentDigest;

  return '$ocptOwnedAssetsFolderName/$assetId/$short';
}

/// Get the path of the thumbnail sitting beside the image [imagePath] (`….jpg` gives
/// `….thumb.jpg`).
String ocptOwnedImageThumbnailPathOf(String imagePath) {
  if (imagePath.endsWith(ocptOwnedImageExtension)) {
    return '${imagePath.substring(0, imagePath.length - ocptOwnedImageExtension.length)}'
        '$ocptOwnedImageThumbnailSuffix';
  }

  return '$imagePath$ocptOwnedImageThumbnailSuffix';
}
