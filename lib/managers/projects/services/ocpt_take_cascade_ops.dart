// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// What the deletion of shots owes the takes hanging off them, written inside the caller's own
/// transaction.
abstract final class OcptTakeCascadeOps {
  /// Tombstone every live take of [shotIds], and the lines its recording devices wrote on each: a
  /// take is a take of its shot and has no meaning without it, and a line belongs to its take.
  ///
  /// **Unguarded**, exactly as `OcptStoryboardService.tombstonePanelsOfShot` is: its callers have
  /// already refused the write on a preview connection and are already inside the transaction that
  /// removes the shots, which is also why it stamps through [stamps], their own instance.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> tombstoneTakesOfShots({
    required OcptProjectDatabase database,
    required List<String> shotIds,
    required OcptRowStampService? stamps,
  }) async {
    if (shotIds.isEmpty) {
      return;
    }

    final rows = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.shotId.isIn(shotIds) & table.isDeleted.not())).get();
    await OcptTakeMediaOps.tombstoneLinesOfTakes(
      database: database,
      takeIds: [for (final row in rows) row.id],
      stamps: stamps,
    );
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }
}
