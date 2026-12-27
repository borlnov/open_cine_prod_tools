// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:path/path.dart' as p;

/// The most a document the app owns may weigh, in bytes: it is copied as it is, so what a relay
/// accepts for one file is what bounds it.
const ocptOwnedDocumentMaxBytes = 20 * 1024 * 1024;

/// Get the extension the file called [fileName] is written with when the app owns it, lowercased
/// and without its dot, or null when it is none of [ocptDocumentFileExtensions], in which case the
/// file is not taken.
String? ocptOwnedDocumentExtensionOf(String fileName) {
  final extension = p.extension(fileName).toLowerCase();
  final bare = extension.isEmpty ? extension : extension.substring(1);

  return ocptDocumentFileExtensions.contains(bare) ? bare : null;
}
