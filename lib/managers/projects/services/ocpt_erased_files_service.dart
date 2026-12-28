// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// The digests of the files of erased people: those no row to keep holds, and those one does.
typedef OcptErasedDigests = ({Set<String> toErase, Set<String> shared});

/// What an erasure says of the files of a person: which `assets` rows had their files erased,
/// which of their digests a relay may still have to keep, and the removal of their files from this
/// device.
///
/// A row is **to erase** when it is deleted, its path is empty and its person is erased
/// (`person_erasures` or `local_erasures`). The erasure keeps its digests, which say which blobs
/// held its files.
///
/// The path of such a row is empty, so its files are found in the folder of the id of the asset
/// ([OcptOwnedImageStore.removeFolderOf]). Nothing outside it is touched, and a file of the
/// user's, wherever it is, is not the app's to remove.
class OcptErasedFilesService extends AbsOcptService {
  /// What removes the files from the disk.
  final OcptOwnedImageStore store;

  /// Class constructor
  const OcptErasedFilesService({required super.logger, this.store = const OcptOwnedImageStore()});

  /// Remove the files of the rows to erase of [database], the writable file of the project at
  /// [projectFilePath], and answer whether any file was removed. It does the same work however
  /// often it runs.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<bool>> sweep({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => guardResult("sweep", () async {
    if (database.refusesUserWrite("sweep")) {
      return false;
    }

    var hasRemoved = false;
    for (final row in await _loadRows(database)) {
      hasRemoved =
          store.removeFolderOf(projectFilePath: projectFilePath, assetId: row.id) || hasRemoved;
    }

    return hasRemoved;
  });

  /// Load the digests of the files to erase of [database]. A digest is **shared** when a row that
  /// is not to erase, live or deleted, holds it too: its blob stays.
  @useResult
  Future<OcptDatabaseResult<OcptErasedDigests>> loadDigests({
    required OcptProjectDatabase database,
  }) => guardResult("loadDigests", () async {
    final rows = await _loadRows(database);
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
  });

  /// Load the rows of [database] whose files are to erase.
  Future<List<OcptAssetRow>> _loadRows(OcptProjectDatabase database) async {
    final erased = {
      for (final row in await database.select(database.ocptPersonErasuresTable).get()) row.personId,
      for (final row in await database.select(database.ocptLocalErasuresTable).get()) row.personId,
    };
    if (erased.isEmpty) {
      return const [];
    }

    final rows = await (database.select(
      database.ocptAssetsTable,
    )..where((table) => table.isDeleted & table.path.equals(''))).get();

    return [
      for (final row in rows)
        if (erased.contains(row.personId)) row,
    ];
  }
}
