// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';

/// Keep the files the app owns when a version is written back, into the working copy or into a
/// preview. Static, since it holds nothing.
abstract final class OcptProjectVersionsOwnedFilesOps {
  /// Get the asset rows of a version, [versionRows], as they are to be written over [database]:
  /// a row the version names by an absolute address, which [database] also holds, takes the path,
  /// the digests and the size [database] has for it.
  ///
  /// The version was captured before the app copied that file beside the project, or by another
  /// device's address for it: bringing the address back would lose the copy, and the file the
  /// address names may be gone or be one this device may not follow. A label the version has none
  /// of is kept with an owned file too, since it is what names the file.
  ///
  /// A row both sides hold with an empty path is one whose person was erased: it keeps the digests
  /// [database] has, which say which files were theirs, over those of a version taken before they
  /// were known.
  ///
  /// An address of a row [database] does not hold is emptied. No row is ever deleted, so a version
  /// of this project names none: such a version came with a file received from somebody else, and
  /// nothing would say who wrote the address, which would then be followed (ADR 0046).
  static Future<List<OcptAssetRow>> withOwnedFilesKept({
    required OcptProjectDatabase database,
    required List<OcptAssetRow> versionRows,
  }) async {
    final currentById = {
      for (final row in await database.select(database.ocptAssetsTable).get()) row.id: row,
    };

    return [
      for (final row in versionRows)
        if (currentById[row.id] case final current? when ocptIsReferencedAssetPath(row.path))
          row.copyWith(
            path: current.path,
            label: row.label.isEmpty && ocptIsOwnedAssetPath(current.path)
                ? current.label
                : row.label,
            contentDigest: Value(current.contentDigest),
            thumbnailDigest: Value(current.thumbnailDigest),
            byteLength: Value(current.byteLength),
          )
        else if (currentById[row.id] case final current?
            when row.path.isEmpty && current.path.isEmpty)
          row.copyWith(
            contentDigest: Value(current.contentDigest ?? row.contentDigest),
            thumbnailDigest: Value(current.thumbnailDigest ?? row.thumbnailDigest),
            byteLength: Value(current.byteLength ?? row.byteLength),
          )
        else if (!currentById.containsKey(row.id) && ocptIsReferencedAssetPath(row.path))
          row.copyWith(path: '')
        else
          row,
    ];
  }
}
