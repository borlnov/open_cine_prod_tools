// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// The digests of the files of erased people: those no row to keep holds, and those one does.
typedef OcptErasedDigests = ({Set<String> toErase, Set<String> shared});

/// The reads of what an erasure says of the files of a person: which `assets` rows had their files
/// erased, and which of their digests a relay may still have to keep.
///
/// A row is **to erase** when it is deleted, its path is empty and its person is erased
/// (`person_erasures` or `local_erasures`). The erasure keeps its digests, which say which blobs
/// held its files.
///
/// Static, since it holds nothing: the sweep of the disk and the deletions on the relay both read
/// through it.
abstract final class OcptErasedAssetOps {
  /// Load the rows of [database] whose files are to erase.
  static Future<List<OcptAssetRow>> loadRows(OcptProjectDatabase database) async {
    final erased = {
      for (final row in await database.select(database.ocptPersonErasuresTable).get()) row.personId,
      for (final row in await database.select(database.ocptLocalErasuresTable).get()) row.personId,
    };
    if (erased.isEmpty) {
      return const [];
    }

    final rows =
        await (database.select(database.ocptAssetsTable)
              ..where((table) => table.isDeleted & table.path.equals('')))
            .get();

    return [
      for (final row in rows)
        if (erased.contains(row.personId)) row,
    ];
  }

  /// Load the digests of the files to erase of [database]. A digest is **shared** when a row that
  /// is not to erase, live or deleted, holds it too: its blob stays.
  static Future<OcptErasedDigests> loadDigests(OcptProjectDatabase database) async {
    final rows = await loadRows(database);
    final erased = {
      for (final row in rows) ...[
        if (row.contentDigest case final digest?) digest,
        if (row.thumbnailDigest case final digest?) digest,
      ],
    };
    if (erased.isEmpty) {
      return (toErase: const <String>{}, shared: const <String>{});
    }

    final erasedIds = {for (final row in rows) row.id};
    final kept = <String>{};
    for (final row in await database.select(database.ocptAssetsTable).get()) {
      if (erasedIds.contains(row.id)) {
        continue;
      }
      kept.addAll([row.contentDigest, row.thumbnailDigest].whereType<String>());
    }

    return (toErase: erased.difference(kept), shared: erased.intersection(kept));
  }
}
