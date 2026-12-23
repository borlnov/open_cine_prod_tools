// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_scene_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_new_take_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';

/// The creation of a take of a shot, written inside the caller's own transaction.
///
/// Every method is **unguarded**: its callers have already refused the write on a preview
/// connection and are already inside the transaction.
class OcptTakeCreateOps {
  /// The columns that say which take a row is, and which a creation owns whatever it is given: they
  /// compete for real when two devices create the same take, the others are defaults.
  static const _identityColumns = {
    'id',
    'kind',
    'soundOnlyKind',
    'shotId',
    'takeNumber',
    'shootingDayId',
    'isDeleted',
  };

  /// Private constructor: the class only holds static methods.
  const OcptTakeCreateOps._();

  /// Create the next take of [shotId], made on [shootingDayId], and answer its id, or null when the
  /// shot no longer exists.
  ///
  /// The take and its lines are the ones [ocptPlanNewTake] plans from what this transaction reads,
  /// which is also what the display of the first take of a shot shows from what the mode holds. Its
  /// number is the highest among the shot's live takes plus one, or [skipTo] when that is strictly
  /// higher ([ocptNextTakeNumber]), or [takeNumber] when it is given, whatever the other takes
  /// hold. The row of that number is **rewritten** as a fresh take: nothing of a take this device
  /// knows was deleted under that number survives. [slateCode] is the shot's code (`2/3`).
  ///
  /// Nobody typed what a take is born with (its verdict, its circle, its devices' numbers...):
  /// when no row exists yet, those columns are stamped at the floor and never beat what a person
  /// wrote on the same take from another device, whichever clock it has. A row a deleted take left
  /// behind is rewritten with real stamps, since the deletion it carries must lose. A take another
  /// device judged and deleted before this one heard of it comes back with what was said of it:
  /// this device recreated the take, and typed nothing against those columns.
  static Future<String?> create({
    required OcptProjectDatabase database,
    required String deviceId,
    required String shotId,
    required String shootingDayId,
    int? skipTo,
    int? takeNumber,
    String slateCode = '',
  }) async {
    final shot = await (database.select(
      database.ocptShotsTable,
    )..where((table) => table.id.equals(shotId) & table.isDeleted.equals(false))).getSingleOrNull();
    if (shot == null) {
      return null;
    }

    final liveRows = [
      for (final row
          in await (database.select(database.ocptTakesTable)
                ..where((table) => table.shotId.equals(shotId) & table.isDeleted.equals(false))
                ..orderBy([(table) => OrderingTerm.asc(table.takeNumber)]))
              .get())
        // An improvised sound-only take attached to the shot is not one of its takes.
        if (!ocptIsImprovisedSoundOnlyTake(
          kind: row.kind,
          id: row.id,
          shotId: row.shotId,
          takeNumber: row.takeNumber,
        ))
          row,
    ];
    final plan = ocptPlanNewTake(
      shot: (
        id: shotId,
        isMos: shot.isMos,
        soundOnlyKind: shot.soundOnlyKind,
        framing: shot.framing,
        sceneId: shot.sceneId,
      ),
      slateCode: slateCode,
      shotTakes: [for (final row in liveRows) OcptTake.fromRow(row)],
      shootingDayId: shootingDayId,
      basis: await OcptTakeMediaOps.readPlanBasis(database, shootingDayId: shootingDayId),
      skipTo: skipTo,
      takeNumber: takeNumber,
    );
    final take = plan.take;
    final current = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.id.equals(take.id))).getSingleOrNull();
    final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
    final next = OcptTakeRow(
      id: take.id,
      kind: take.kind,
      soundOnlyKind: take.soundOnlyKind,
      shotId: shotId,
      label: take.label,
      takeNumber: take.takeNumber,
      shootingDayId: shootingDayId,
      result: take.verdict,
      isCircled: take.isCircled,
      isMos: take.isMos,
      recordedAt: take.recordedAt,
      sortKey: ocptFractionalKeyBetween(before: liveRows.isEmpty ? null : liveRows.last.sortKey),
      isDeleted: false,
    );
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptTakesTable,
      rowId: take.id,
      current: current,
      next: next,
      floorColumns: {
        for (final column in next.toJson().keys)
          if (!_identityColumns.contains(column)) column,
      },
      stamps: stamps,
    );
    if (take.isSoundOnly) {
      await OcptTakeSceneOps.writeSceneIds(
        database: database,
        stamps: stamps,
        takeId: take.id,
        sceneIds: take.sceneIds.toSet(),
      );
    }
    await OcptTakeMediaOps.writePlanSteps(
      database: database,
      stamps: stamps,
      steps: plan.steps,
      isProposed: true,
    );
    await stamps.flush(database);

    return take.id;
  }

  /// Make sure the take number [takeNumber] of [shotId] exists, and answer its id, or null when the
  /// shot no longer exists.
  ///
  /// A live take of that number is **left exactly as it is** (it may have been created, timed or
  /// judged by another device since the caller looked), which is what separates this from
  /// [create]: the id is deterministic, so two devices ensuring the same take end on the same row.
  /// A number whose row is a tombstone or absent is created.
  static Future<String?> ensure({
    required OcptProjectDatabase database,
    required String deviceId,
    required String shotId,
    required int takeNumber,
    required String shootingDayId,
    String slateCode = '',
  }) async {
    final id = ocptTakeId(shotId: shotId, takeNumber: takeNumber);
    final live = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.id.equals(id) & table.isDeleted.equals(false))).getSingleOrNull();
    if (live != null) {
      return id;
    }

    return create(
      database: database,
      deviceId: deviceId,
      shotId: shotId,
      shootingDayId: shootingDayId,
      takeNumber: takeNumber,
      slateCode: slateCode,
    );
  }
}
