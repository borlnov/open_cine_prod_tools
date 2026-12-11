// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_shot_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_scene_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_tag_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_active_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_added_on_set_origins.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Reads and writes what the on-set mode keeps of the shoot itself: the shot being shot on each
/// shooting day (`active_shots`) and the takes of each shot (`takes`).
///
/// A shot's own status (validated, to redo) is not written here: it is the shot list's column, and
/// `OcptShotListService.updateShot` writes it, so the shot list and the schedule follow without
/// anything else to tell.
///
/// A **planned sound-only shot** (a shot with a `soundOnlyKind`) is shot like any other: its takes
/// are keyed over the shot and the number, kind sound-only, with the nature and the label of the
/// shot copied onto them and the sequence of the shot attached to them. They get recorder lines
/// only. A sound-only take improvised on set is written by `OcptOnSetSoundOnlyService` and is never
/// a take of a shot, whatever shot it is attached to: every count of the takes of a shot here
/// leaves it out.
///
/// **The number of a take is computed, never stored apart.** The next one is the highest number
/// among the shot's live takes plus one ([ocptNextTakeNumber]), and a take's id is deterministic
/// over its shot and its number, so a number given back by deleting the last take is taken again by
/// rewriting the very row that held it.
class OcptOnSetService extends AbsOcptService {
  /// Resolves the device id every stamp [setActiveShot] makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptOnSetService({required super.logger, required this.deviceId});

  /// Get the live designation of every shooting day that has one, keyed by the day's id.
  @useResult
  Future<OcptDatabaseResult<Map<String, OcptActiveShot>>> loadActiveShots({
    required OcptProjectDatabase database,
  }) => guardResult("loadActiveShots", () async {
    final rows = await (database.select(
      database.ocptActiveShotsTable,
    )..where((table) => table.isDeleted.equals(false))).get();

    return {for (final row in rows) row.id: OcptActiveShot.fromRow(row)};
  });

  /// Designate [shotId] as the shot being shot on [dayId], or clear the designation when
  /// [shotId] is null.
  ///
  /// The row of a day is written whole, whoever designated before: the last designation wins.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setActiveShot({
    required OcptProjectDatabase database,
    required String dayId,
    required String? shotId,
  }) => guardOutcome("setActiveShot", () async {
    if (database.refusesUserWrite("setActiveShot")) {
      return;
    }

    await database.transaction(() async {
      final current = await (database.select(
        database.ocptActiveShotsTable,
      )..where((table) => table.id.equals(dayId))).getSingleOrNull();
      final deviceIdValue = await deviceId();
      final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceIdValue);
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptActiveShotsTable,
        rowId: dayId,
        current: current,
        next: OcptActiveShotRow(
          id: dayId,
          shotId: shotId,
          setAt: DateTime.now().toUtc(),
          setByDeviceId: deviceIdValue,
          isDeleted: false,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Forward to [OcptOnSetShotOps.createShotOnSet]: add a shot to the sequence [sceneId] during the
  /// shoot, marked as to be completed, optionally taking over [takeOverShotId], and enter it in the
  /// shooting day [dayId] right after [afterShotId]. Answers the id of the new shot.
  ///
  /// The refusal of a preview, or a sequence that no longer exists, is what makes the id nullable:
  /// null means no shot was created.
  @useResult
  Future<OcptDatabaseResult<String>> createShotOnSet({
    required OcptProjectDatabase database,
    required String sceneId,
    required String dayId,
    String? afterShotId,
    String? takeOverShotId,
  }) => guardResult(
    "createShotOnSet",
    () => OcptOnSetShotOps.createShotOnSet(
      deviceId: deviceId,
      database: database,
      sceneId: sceneId,
      dayId: dayId,
      afterShotId: afterShotId,
      takeOverShotId: takeOverShotId,
    ),
  );

  /// Forward to [OcptOnSetShotOps.addedOnSetOrigins], and answer with it the id of this device, so
  /// that a caller can tell the shots it added itself from the others'.
  @useResult
  Future<OcptDatabaseResult<OcptAddedOnSetOrigins>> loadAddedOnSetOrigins({
    required OcptProjectDatabase database,
  }) => guardResult(
    "loadAddedOnSetOrigins",
    () async => OcptAddedOnSetOrigins(
      ownDeviceId: await deviceId(),
      deviceIdByShotId: await OcptOnSetShotOps.addedOnSetOrigins(database: database),
    ),
  );

  /// Get every live take of the project, ordered by shot then by take number: the takes of the
  /// shots, the takes of the planned sound-only shots and the sound-only takes improvised on set,
  /// which come first, with no shot or with the one they are attached to.
  @useResult
  Future<OcptDatabaseResult<List<OcptTake>>> loadTakes({required OcptProjectDatabase database}) =>
      guardResult("loadTakes", () async {
        final rows =
            await (database.select(database.ocptTakesTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([
                    (table) => OrderingTerm.asc(table.shotId),
                    (table) => OrderingTerm.asc(table.takeNumber),
                  ]))
                .get();
        final sceneIds = await OcptTakeSceneOps.liveSceneIdsByTake(database);

        return [for (final row in rows) OcptTake.fromRow(row, sceneIds: sceneIds[row.id] ?? [])];
      });

  /// Create the next take of [shotId], made on the shooting day [shootingDayId], and return its id.
  ///
  /// Its number is the highest among the shot's live takes plus one, or [skipTo] when that is
  /// strictly higher ([ocptNextTakeNumber]). The take is a fresh row, with no verdict, not circled
  /// and not timed: when the row of that number exists as a tombstone (the take was deleted and its
  /// number given back), that very row is rewritten, so nothing of the old take survives. The first
  /// take of a shot inherits the shot's `isMos`, a later one the `isMos` of the shot's last take,
  /// so that sound put back or taken off on set holds for the takes that follow; and the lines of
  /// the recording devices that the previous take carries, each with its number proposed
  /// ([OcptTakeMediaOps.prefillTake]). [slateCode] is the shot's code (`2/3`), which a device that
  /// names its files after the slate composes with the take number.
  ///
  /// The refusal of a preview, or a shot that no longer exists, is what makes the id nullable: null
  /// means no take was created.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> createTake({
    required OcptProjectDatabase database,
    required String shotId,
    required String shootingDayId,
    int? skipTo,
    String slateCode = '',
  }) => guardResult("createTake", () async {
    if (database.refusesUserWrite("createTake")) {
      return null;
    }

    return database.transaction<String?>(() async {
      final shot =
          await (database.select(database.ocptShotsTable)
                ..where((table) => table.id.equals(shotId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (shot == null) {
        return null;
      }

      final liveTakes = [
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
      final isSoundOnly = shot.soundOnlyKind != null;
      // The first take of a shot has sound as the shot list plans it; a later one follows the take
      // before it, so a correction made on set holds for the takes that follow.
      final isMos = liveTakes.isEmpty ? shot.isMos : liveTakes.last.isMos;
      final number = ocptNextTakeNumber(
        liveNumbers: [for (final take in liveTakes) take.takeNumber],
        skipTo: skipTo,
      );
      final id = ocptTakeId(shotId: shotId, takeNumber: number);
      final current = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      final deviceIdValue = await deviceId();
      final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceIdValue);
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: id,
        current: current,
        next: OcptTakeRow(
          id: id,
          kind: isSoundOnly ? OcptTakeKind.soundOnly : OcptTakeKind.picture,
          soundOnlyKind: shot.soundOnlyKind,
          shotId: shotId,
          label: isSoundOnly ? shot.framing : '',
          takeNumber: number,
          shootingDayId: shootingDayId,
          result: OcptTakeVerdict.undecided,
          isCircled: false,
          isMos: isMos,
          recordedAt: DateTime.now().toUtc(),
          sortKey: ocptFractionalKeyBetween(
            before: liveTakes.isEmpty ? null : liveTakes.last.sortKey,
          ),
          isDeleted: false,
        ),
        stamps: stamps,
      );
      if (isSoundOnly) {
        await OcptTakeMediaOps.prefillRecorders(
          database: database,
          stamps: stamps,
          takeId: id,
          takeNumber: number,
          shootingDayId: shootingDayId,
          slateCode: slateCode,
        );
        await OcptTakeSceneOps.writeSceneIds(
          database: database,
          stamps: stamps,
          takeId: id,
          sceneIds: {if (shot.sceneId != null) shot.sceneId!},
        );
      } else {
        await OcptTakeMediaOps.prefillTake(
          database: database,
          stamps: stamps,
          takeId: id,
          takeNumber: number,
          shootingDayId: shootingDayId,
          slateCode: slateCode,
          hasSound: !isMos,
        );
      }
      await stamps.flush(database);

      return id;
    });
  });

  /// Write [verdict] as what the script supervisor decided about the take [takeId].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setTakeVerdict({
    required OcptProjectDatabase database,
    required String takeId,
    required OcptTakeVerdict verdict,
  }) => guardOutcome(
    "setTakeVerdict",
    () => _updateTake("setTakeVerdict", database, takeId, (row) => row.copyWith(result: verdict)),
  );

  /// Circle the take [takeId], or take the circle off when [isCircled] is false.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setTakeCircled({
    required OcptProjectDatabase database,
    required String takeId,
    required bool isCircled,
  }) => guardOutcome(
    "setTakeCircled",
    () => _updateTake(
      "setTakeCircled",
      database,
      takeId,
      (row) => row.copyWith(isCircled: isCircled),
    ),
  );

  /// Write how long the take [takeId] ran, in milliseconds.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setTakeDuration({
    required OcptProjectDatabase database,
    required String takeId,
    required int durationMs,
  }) => guardOutcome(
    "setTakeDuration",
    () => _updateTake(
      "setTakeDuration",
      database,
      takeId,
      (row) => row.copyWith(durationMs: Value(durationMs)),
    ),
  );

  /// Delete the take [takeId]: its row becomes a tombstone, and so do the lines its recording
  /// devices wrote on it, its links to sequences and its tags. When it was the highest numbered of
  /// its shot, its number is given back to the next take.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deleteTake({
    required OcptProjectDatabase database,
    required String takeId,
  }) => guardOutcome(
    "deleteTake",
    () => _updateTake(
      "deleteTake",
      database,
      takeId,
      (row) => row.copyWith(isDeleted: true),
      onWritten: (stamps) async {
        await OcptTakeMediaOps.tombstoneLinesOfTakes(
          database: database,
          takeIds: [takeId],
          stamps: stamps,
        );
        await OcptTakeSceneOps.tombstoneLinksOfTakes(
          database: database,
          takeIds: [takeId],
          stamps: stamps,
        );
        await OcptTakeTagOps.tombstoneTagsOfTakes(
          database: database,
          takeIds: [takeId],
          stamps: stamps,
        );
        await OcptTakeSceneOps.clearRelatedTakes(
          database: database,
          takeIds: [takeId],
          stamps: stamps,
        );
      },
    ),
  );

  /// Rewrite the live take [takeId] as [change] makes it, stamping what changed. A take that is
  /// gone or already deleted is left alone.
  Future<void> _updateTake(
    String operation,
    OcptProjectDatabase database,
    String takeId,
    OcptTakeRow Function(OcptTakeRow row) change, {
    Future<void> Function(OcptRowStampService stamps)? onWritten,
  }) async {
    if (database.refusesUserWrite(operation)) {
      return;
    }

    await database.transaction(() async {
      final current =
          await (database.select(database.ocptTakesTable)
                ..where((table) => table.id.equals(takeId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: takeId,
        current: current,
        next: change(current),
        stamps: stamps,
      );
      await onWritten?.call(stamps);
      await stamps.flush(database);
    });
  }
}
