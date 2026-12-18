// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_scene_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_places.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Reads and writes the sound-only takes **improvised on set**: a recording with no camera that the
/// script supervisor starts without a planned shot behind it.
///
/// Such a take is a row of `takes` with the kind sound-only, whose id is deterministic over its
/// shooting day, the word `sound` and its number ([ocptSoundOnlyTakeId]), so two devices that start
/// the same one write the same row. It is numbered **per day**, whatever its nature, among the
/// improvised takes of the day alone. It is never a take of a shot: it may be attached to one
/// (`takes.shotId`), to a take, to sequences (`take_scenes`), to a location and to a set, none of
/// it required, and all of it editable. It gets recorder lines only, and consumes the next number
/// of each recorder.
///
/// Its verdict, its circle, its duration and its deletion are written like any take's, by
/// `OcptOnSetService`. A planned sound-only take is written there too: it is a take of its shot.
class OcptOnSetSoundOnlyService extends AbsOcptService {
  /// Resolves the device id every stamp this service makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptOnSetSoundOnlyService({required super.logger, required this.deviceId});

  /// Get the live locations and sets of the project, in the order of the Resources.
  @useResult
  Future<OcptDatabaseResult<OcptOnSetPlaces>> loadPlaces({required OcptProjectDatabase database}) =>
      guardResult("loadPlaces", () async {
        final locations =
            await (database.select(database.ocptLocationsTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
                .get();
        final sets =
            await (database.select(database.ocptSetsTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
                .get();
        final locationIds = {for (final location in locations) location.id};

        return OcptOnSetPlaces(
          locations: [
            for (final location in locations)
              OcptOnSetLocationRef(id: location.id, name: location.name),
          ],
          sets: [
            for (final set in sets)
              if (locationIds.contains(set.locationId))
                OcptOnSetSetRef(id: set.id, locationId: set.locationId, name: set.name),
          ],
        );
      });

  /// Create the next sound-only take of the shooting day [shootingDayId], of nature [kind],
  /// attached to [attachments], and return its id.
  ///
  /// Its number is the highest among the live improvised takes of the day plus one, whatever their
  /// nature. The row of that id is rewritten when the number was given back by a deleted take. It
  /// is born with the lines of the sound recorders, the first one (`Son`) being declared when the
  /// project has none, and no camera line.
  ///
  /// Null means no take was created: a preview refused it.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> createSoundOnly({
    required OcptProjectDatabase database,
    required String shootingDayId,
    required OcptSoundOnlyKind kind,
    OcptSoundOnlyAttachments attachments = OcptSoundOnlyAttachments.none,
  }) => guardResult("createSoundOnly", () async {
    if (database.refusesUserWrite("createSoundOnly")) {
      return null;
    }

    return database.transaction<String?>(() async {
      final dayTakes = [
        for (final row
            in await (database.select(database.ocptTakesTable)
                  ..where(
                    (table) =>
                        table.shootingDayId.equals(shootingDayId) &
                        table.isDeleted.equals(false) &
                        table.kind.equals(OcptTakeKind.soundOnly.name),
                  )
                  ..orderBy([(table) => OrderingTerm.asc(table.takeNumber)]))
                .get())
          if (ocptIsImprovisedSoundOnlyTake(
            kind: row.kind,
            id: row.id,
            shotId: row.shotId,
            takeNumber: row.takeNumber,
          ))
            row,
      ];
      final number = ocptNextTakeNumber(
        liveNumbers: [for (final take in dayTakes) take.takeNumber],
      );
      final id = ocptSoundOnlyTakeId(shootingDayId: shootingDayId, takeNumber: number);
      final current = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: id,
        current: current,
        next: OcptTakeRow(
          id: id,
          kind: OcptTakeKind.soundOnly,
          soundOnlyKind: kind,
          shotId: attachments.shotId,
          relatedTakeId: attachments.relatedTakeId,
          locationId: attachments.locationId,
          setId: attachments.setId,
          label: '',
          takeNumber: number,
          shootingDayId: shootingDayId,
          result: OcptTakeVerdict.undecided,
          isCircled: false,
          isMos: false,
          recordedAt: DateTime.now().toUtc(),
          sortKey: ocptFractionalKeyBetween(
            before: dayTakes.isEmpty ? null : dayTakes.last.sortKey,
          ),
          isDeleted: false,
        ),
        stamps: stamps,
      );
      await OcptTakeSceneOps.writeSceneIds(
        database: database,
        stamps: stamps,
        takeId: id,
        sceneIds: attachments.sceneIds.toSet(),
      );
      await OcptTakeMediaOps.prefillRecorders(
        database: database,
        stamps: stamps,
        takeId: id,
        takeNumber: number,
        shootingDayId: shootingDayId,
        slateCode: '',
        isSoundOnly: true,
      );
      await stamps.flush(database);

      return id;
    });
  });

  /// Write [label] as the free label of the sound-only take [takeId].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setLabel({
    required OcptProjectDatabase database,
    required String takeId,
    required String label,
  }) => guardOutcome("setLabel", () async {
    if (database.refusesUserWrite("setLabel")) {
      return;
    }

    await database.transaction(() async {
      final current = await _liveSoundOnly(database, takeId);
      if (current == null || current.label == label) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: takeId,
        current: current,
        next: current.copyWith(label: label),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Replace everything the improvised sound-only take [takeId] is attached to by [attachments]:
  /// its shot, its take, its location, its set and its sequences, in one write.
  ///
  /// A take that is not an improvised sound-only take is left alone.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setAttachments({
    required OcptProjectDatabase database,
    required String takeId,
    required OcptSoundOnlyAttachments attachments,
  }) => guardOutcome("setAttachments", () async {
    if (database.refusesUserWrite("setAttachments")) {
      return;
    }

    await database.transaction(() async {
      final current = await _liveSoundOnly(database, takeId);
      if (current == null ||
          !ocptIsImprovisedSoundOnlyTake(
            kind: current.kind,
            id: current.id,
            shotId: current.shotId,
            takeNumber: current.takeNumber,
          )) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: takeId,
        current: current,
        next: current.copyWith(
          shotId: Value(attachments.shotId),
          relatedTakeId: Value(attachments.relatedTakeId),
          locationId: Value(attachments.locationId),
          setId: Value(attachments.setId),
        ),
        stamps: stamps,
      );
      await OcptTakeSceneOps.writeSceneIds(
        database: database,
        stamps: stamps,
        takeId: takeId,
        sceneIds: attachments.sceneIds.toSet(),
      );
      await stamps.flush(database);
    });
  });

  /// Read the live sound-only take [takeId], or null when it is gone, deleted or a picture take.
  Future<OcptTakeRow?> _liveSoundOnly(OcptProjectDatabase database, String takeId) =>
      (database.select(database.ocptTakesTable)..where(
            (table) =>
                table.id.equals(takeId) &
                table.isDeleted.equals(false) &
                table.kind.equals(OcptTakeKind.soundOnly.name),
          ))
          .getSingleOrNull();
}
