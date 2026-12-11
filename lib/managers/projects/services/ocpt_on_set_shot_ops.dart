// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_blocks_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_rows.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_create_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_rows.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';

/// The shots the on-set mode adds during the shoot: the creation of one, which marks it, fills it
/// from the shot being shot and enters it in the day, and the question of who added the ones that
/// are still to be completed.
///
/// What `OcptOnSetService` forwards to.
abstract final class OcptOnSetShotOps {
  /// Create a shot at the end of the scene [sceneId], mark it as added on set, and enter it in the
  /// shooting day [dayId], all in one transaction, and return its id. Nobody is renumbered: the new
  /// shot takes the next rank of its sequence.
  ///
  /// The shot is marked `needsCheck` with [OcptShotCheckReason.addedOnSet]. When [takeOverShotId]
  /// names a live shot, the new one takes over its characters (the live ones among them), shot
  /// size, abbreviation, lens, recording format, sound note and `isMos` flag, and none of its
  /// coverage, storyboard, estimated duration or status.
  ///
  /// The day gets a shot block placed right after the last block placing [afterShotId] on that
  /// day, in the same slot; with no such block, at the end of the first slot of the day. A day
  /// without a slot gets no block.
  ///
  /// Answers null when the preview refuses the write or the scene is gone.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  static Future<String?> createShotOnSet({
    required OcptDeviceIdGetter deviceId,
    required OcptProjectDatabase database,
    required String sceneId,
    required String dayId,
    String? afterShotId,
    String? takeOverShotId,
  }) async {
    if (database.refusesUserWrite("createShotOnSet")) {
      return null;
    }

    return database.transaction<String?>(() async {
      final scene = await (database.select(
        database.ocptScenesTable,
      )..where((table) => table.id.equals(sceneId) & table.isDeleted.not())).getSingleOrNull();
      if (scene == null) {
        return null;
      }

      final template = takeOverShotId == null
          ? null
          : await OcptShotListRows.liveShotRowOrNull(database: database, shotId: takeOverShotId);

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      final id = await OcptShotListCreateOps.appendShot(
        database: database,
        stamps: stamps,
        screenplayId: scene.screenplayId,
        sceneId: sceneId,
        template: template,
        checkReason: OcptShotCheckReason.addedOnSet,
      );
      if (template != null) {
        await _copyCharacters(database: database, stamps: stamps, from: template.id, to: id);
      }
      await stamps.flush(database);

      await _placeInDay(
        deviceId: deviceId,
        database: database,
        dayId: dayId,
        shotId: id,
        afterShotId: afterShotId,
      );

      return id;
    });
  }

  /// Get who added each live shot that is still marked as added on set, keyed by the shot's id: the
  /// device id the stamp of its check reason carries, which is the device that created it.
  ///
  /// A shot with no such stamp (a project that was never synchronised) is left out.
  static Future<Map<String, String>> addedOnSetOrigins({
    required OcptProjectDatabase database,
  }) async {
    final rows =
        await (database.select(database.ocptShotsTable)..where(
              (table) =>
                  table.isDeleted.not() &
                  table.needsCheck.equals(true) &
                  table.checkReason.equalsValue(OcptShotCheckReason.addedOnSet),
            ))
            .get();
    if (rows.isEmpty) {
      return const {};
    }

    final ids = [for (final row in rows) row.id];
    final stamps =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (table) =>
                  table.targetTableName.equals(database.ocptShotsTable.actualTableName) &
                  table.columnName.equals("checkReason") &
                  table.rowId.isIn(ids),
            ))
            .get();

    return {for (final stamp in stamps) stamp.rowId: stamp.deviceId};
  }

  /// Give the shot [to] the live characters of the shot [from], in the same order.
  static Future<void> _copyCharacters({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String from,
    required String to,
  }) async {
    final rows = await OcptShotListRows.characterRowsOfShot(database: database, shotId: from);
    var position = 0;
    for (final row in rows) {
      if (!await OcptShotListRows.liveRoleExists(database: database, roleId: row.roleId)) {
        continue;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptShotCharactersTable,
        rowId: ocptCompositeRowStampKey([to, row.roleId]),
        current: null,
        next: OcptShotCharacterRow(
          shotId: to,
          roleId: row.roleId,
          position: position++,
          sortKey: row.sortKey,
          isDeleted: false,
        ),
        stamps: stamps,
      );
    }
  }

  /// Enter the shot [shotId] in the day [dayId]: right after the last block of [afterShotId] in
  /// that block's slot, else at the end of the first slot.
  static Future<void> _placeInDay({
    required OcptDeviceIdGetter deviceId,
    required OcptProjectDatabase database,
    required String dayId,
    required String shotId,
    required String? afterShotId,
  }) async {
    final dayBlocks = await OcptScheduleRows.liveBlockRowsOfDay(database: database, dayId: dayId);
    final afterBlocks = [
      for (final block in dayBlocks)
        if (afterShotId != null &&
            block.kind == OcptShootingBlockKind.shot &&
            block.shotId == afterShotId)
          block,
    ];

    String? slotId;
    int? atPosition;
    if (afterBlocks.isNotEmpty) {
      final after = afterBlocks.last;
      final slotBlocks = await OcptScheduleRows.liveBlockRowsOfSlot(
        database: database,
        slotId: after.slotId,
      );
      slotId = after.slotId;
      atPosition = slotBlocks.indexWhere((block) => block.id == after.id) + 1;
    } else {
      final slots = await OcptScheduleRows.liveSlotRows(database: database, dayId: dayId);
      slotId = slots.isEmpty ? null : slots.first.id;
    }
    if (slotId == null) {
      return;
    }

    final _ = await OcptScheduleBlocksOps.placeShot(
      deviceId: deviceId,
      database: database,
      slotId: slotId,
      shotId: shotId,
      atPosition: atPosition,
    );
  }
}
