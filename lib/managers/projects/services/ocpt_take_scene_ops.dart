// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';

/// What a sound-only take owes its sequences, written inside the caller's own transaction: the id
/// of a link, the reading of the live ones, the writing of a set of sequences and the burial of
/// the links of a take that goes.
///
/// Every method is **unguarded**: its callers have already refused the write on a preview
/// connection and are already inside the transaction, which is also why they stamp through their
/// own [OcptRowStampService].
abstract final class OcptTakeSceneOps {
  /// Get the deterministic id of the link of the take [takeId] to the scene [sceneId].
  static String linkId(String takeId, String sceneId) =>
      ocptDeterministicLinkId(tableName: 'take_scenes', parentIds: [takeId, sceneId]);

  /// Read the ids of the scenes each live link of [takeIds] names, by take id.
  static Future<Map<String, List<String>>> liveSceneIdsByTake(
    OcptProjectDatabase database, {
    Iterable<String>? takeIds,
  }) async {
    final query = database.select(database.ocptTakeScenesTable)
      ..where((table) => table.isDeleted.equals(false));
    if (takeIds != null) {
      query.where((table) => table.takeId.isIn(takeIds));
    }
    final rows = await query.get();
    final byTake = <String, List<String>>{};
    for (final row in rows) {
      byTake.putIfAbsent(row.takeId, () => []).add(row.sceneId);
    }

    return byTake;
  }

  /// Write the links of [takeId] so that its live ones name exactly [sceneIds]: a missing link is
  /// written (the row of that id is brought back to life when it was buried), and a live one that
  /// is not wanted any more is buried.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> writeSceneIds({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required Set<String> sceneIds,
  }) async {
    final rows = await (database.select(
      database.ocptTakeScenesTable,
    )..where((table) => table.takeId.equals(takeId))).get();
    final byScene = {for (final row in rows) row.sceneId: row};

    for (final sceneId in sceneIds) {
      final current = byScene[sceneId];
      if (current != null && !current.isDeleted) {
        continue;
      }

      final id = linkId(takeId, sceneId);
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeScenesTable,
        rowId: id,
        current: current,
        next:
            current?.copyWith(isDeleted: false) ??
            OcptTakeSceneRow(id: id, takeId: takeId, sceneId: sceneId, isDeleted: false),
        stamps: stamps,
      );
    }

    for (final row in rows) {
      if (row.isDeleted || sceneIds.contains(row.sceneId)) {
        continue;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeScenesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }

  /// Bury every live link of the takes [takeIds]: a take owns the links to its sequences, and has
  /// no use of them once it is gone.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> tombstoneLinksOfTakes({
    required OcptProjectDatabase database,
    required List<String> takeIds,
    required OcptRowStampService? stamps,
  }) async {
    if (takeIds.isEmpty) {
      return;
    }

    final rows = await (database.select(
      database.ocptTakeScenesTable,
    )..where((table) => table.takeId.isIn(takeIds) & table.isDeleted.not())).get();
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeScenesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }

  /// Take the take [takeIds] off every live take that completes one of them: a sound-only take
  /// keeps its other attachments when the take it was attached to goes.
  static Future<void> clearRelatedTakes({
    required OcptProjectDatabase database,
    required List<String> takeIds,
    required OcptRowStampService? stamps,
  }) async {
    if (takeIds.isEmpty) {
      return;
    }

    final rows = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.relatedTakeId.isIn(takeIds) & table.isDeleted.not())).get();
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(relatedTakeId: const Value(null)),
        stamps: stamps,
      );
    }
  }
}
