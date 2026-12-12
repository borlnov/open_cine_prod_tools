// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// What a shot and a take owe the on-set photos about them, written inside the caller's own
/// transaction: the burial of the photos of a shot or a take that goes.
///
/// **Only the row is buried**: the image file of a photo is never deleted
/// (`docs/adr/0039-owned-photos-next-to-the-project.md`), so a restored version finds it again.
///
/// Every method is **unguarded**: its callers have already refused the write on a preview
/// connection and are already inside the transaction, which is also why they stamp through their
/// own [OcptRowStampService].
abstract final class OcptOnSetPhotoOps {
  /// Bury every live on-set photo about the shots [shotIds]: a shot owns its photos, as it owns
  /// its notes. A photo about a whole sequence is not about a shot and stays.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> tombstonePhotosOfShots({
    required OcptProjectDatabase database,
    required List<String> shotIds,
    required OcptRowStampService? stamps,
  }) async {
    if (shotIds.isEmpty) {
      return;
    }

    final rows =
        await (database.select(database.ocptAssetsTable)..where(
              (table) =>
                  table.kind.equals(OcptAssetKind.onSetPhoto.name) &
                  table.shotId.isIn(shotIds) &
                  table.isDeleted.not(),
            ))
            .get();
    await _bury(database, rows, stamps);
  }

  /// Bury every live on-set photo about the takes [takeIds]: a take owns its photos.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> tombstonePhotosOfTakes({
    required OcptProjectDatabase database,
    required List<String> takeIds,
    required OcptRowStampService? stamps,
  }) async {
    if (takeIds.isEmpty) {
      return;
    }

    final rows =
        await (database.select(database.ocptAssetsTable)..where(
              (table) =>
                  table.kind.equals(OcptAssetKind.onSetPhoto.name) &
                  table.takeId.isIn(takeIds) &
                  table.isDeleted.not(),
            ))
            .get();
    await _bury(database, rows, stamps);
  }

  /// Tombstone [rows], leaving their files where they are.
  static Future<void> _bury(
    OcptProjectDatabase database,
    List<OcptAssetRow> rows,
    OcptRowStampService? stamps,
  ) async {
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptAssetsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }
}
