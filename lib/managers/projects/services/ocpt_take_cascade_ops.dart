// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_note_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_scene_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_tag_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';

/// What the deletion of shots owes the takes hanging off them, written inside the caller's own
/// transaction.
abstract final class OcptTakeCascadeOps {
  /// Get the live takes that belong to one of [shotIds]: its picture takes, or those of a planned
  /// sound-only shot. A sound-only take improvised on set is none of them, whatever shot it is
  /// attached to.
  static Future<List<OcptTakeRow>> liveTakesOfShots({
    required OcptProjectDatabase database,
    required List<String> shotIds,
  }) async {
    if (shotIds.isEmpty) {
      return const [];
    }

    final rows = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.shotId.isIn(shotIds) & table.isDeleted.not())).get();

    return [
      for (final row in rows)
        if (!_isImprovised(row)) row,
    ];
  }

  /// Tombstone every live take of [shotIds], and the lines its recording devices wrote on each and
  /// its links to sequences and its tags: a take is a take of its shot and has no meaning without
  /// it, and a line belongs to its take. The continuity notes and the on-set photos about
  /// those shots go with them, and the photos about a buried take.
  ///
  /// **A sound-only take improvised on set is not a take of the shot** it is attached to: it stays,
  /// and only loses that attachment, and the one to a take that goes with the shot.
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

    await OcptOnSetNoteOps.tombstoneNotesOfShots(
      database: database,
      shotIds: shotIds,
      stamps: stamps,
    );

    await OcptOnSetPhotoOps.tombstonePhotosOfShots(
      database: database,
      shotIds: shotIds,
      stamps: stamps,
    );

    final rows = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.shotId.isIn(shotIds) & table.isDeleted.not())).get();
    final buried = [
      for (final row in rows)
        if (!_isImprovised(row)) row,
    ];
    final buriedIds = [for (final row in buried) row.id];
    await OcptTakeMediaOps.tombstoneLinesOfTakes(
      database: database,
      takeIds: buriedIds,
      stamps: stamps,
    );
    await OcptTakeSceneOps.tombstoneLinksOfTakes(
      database: database,
      takeIds: buriedIds,
      stamps: stamps,
    );
    await OcptTakeTagOps.tombstoneTagsOfTakes(
      database: database,
      takeIds: buriedIds,
      stamps: stamps,
    );
    await OcptOnSetPhotoOps.tombstonePhotosOfTakes(
      database: database,
      takeIds: buriedIds,
      stamps: stamps,
    );
    for (final row in buried) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }

    await OcptTakeSceneOps.clearRelatedTakes(
      database: database,
      takeIds: buriedIds,
      stamps: stamps,
    );
    for (final row in rows) {
      if (!_isImprovised(row)) {
        continue;
      }

      // Read again: clearing the related take may have rewritten this very row.
      final current = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals(row.id))).getSingle();
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: row.id,
        current: current,
        next: current.copyWith(shotId: const Value(null)),
        stamps: stamps,
      );
    }
  }

  /// Tell whether [row] is a sound-only take improvised on set, only attached to its shot.
  static bool _isImprovised(OcptTakeRow row) => ocptIsImprovisedSoundOnlyTake(
    kind: row.kind,
    id: row.id,
    shotId: row.shotId,
    takeNumber: row.takeNumber,
  );
}
