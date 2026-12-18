// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// What a shot owes the continuity notes about it, written inside the caller's own transaction: the
/// burial of the notes of a shot that goes.
///
/// Every method is **unguarded**: its callers have already refused the write on a preview
/// connection and are already inside the transaction, which is also why they stamp through their
/// own [OcptRowStampService].
abstract final class OcptOnSetNoteOps {
  /// Bury every live note about the shots [shotIds]: a shot owns its notes, and has no use of them
  /// once it is gone. A note about a whole sequence is not about a shot and stays.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> tombstoneNotesOfShots({
    required OcptProjectDatabase database,
    required List<String> shotIds,
    required OcptRowStampService? stamps,
  }) async {
    if (shotIds.isEmpty) {
      return;
    }

    final rows = await (database.select(
      database.ocptOnSetNotesTable,
    )..where((table) => table.shotId.isIn(shotIds) & table.isDeleted.not())).get();
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptOnSetNotesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }
}
