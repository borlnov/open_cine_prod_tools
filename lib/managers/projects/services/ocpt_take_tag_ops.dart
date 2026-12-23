// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// What a take owes its notes, written inside the caller's own transaction: the burial of the tags
/// of a take that goes.
///
/// Every method is **unguarded**: its callers have already refused the write on a preview
/// connection and are already inside the transaction, which is also why they stamp through their
/// own [OcptRowStampService].
abstract final class OcptTakeTagOps {
  /// Bury every live tag of the takes [takeIds]: a take owns its notes, and has no use of them once
  /// it is gone.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> tombstoneTagsOfTakes({
    required OcptProjectDatabase database,
    required List<String> takeIds,
    required OcptRowStampService? stamps,
  }) async {
    if (takeIds.isEmpty) {
      return;
    }

    final rows = await (database.select(
      database.ocptTakeTagsTable,
    )..where((table) => table.takeId.isIn(takeIds) & table.isDeleted.not())).get();
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeTagsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }
}
