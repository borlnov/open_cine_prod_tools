// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_new_take_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// What the recording devices owe a take, written inside the caller's own transaction: the ids of
/// their rows, the reading of the live lines, the lines a new take is born with, and the burial of
/// the lines of a take that goes.
///
/// Every method is **unguarded**: its callers have already refused the write on a preview
/// connection and are already inside the transaction, which is also why they stamp through their
/// own [OcptRowStampService].
abstract final class OcptTakeMediaOps {
  /// The columns of a line nobody typed when a take is born with it: its reel, the number
  /// proposed, the lens and the camera body carried on, and the unverified, undecided state.
  static const _lineDefaultColumns = {
    'loadId',
    'fileNumber',
    'lens',
    'elementId',
    'isVerified',
    'verdict',
  };

  /// The columns of a reel nobody typed when a take opens it.
  static const _loadDefaultColumns = {
    'cardId',
    'shootingDayId',
    'mountedAt',
    'offloadedAt',
    'offloadedBy',
    'backupCount',
    'notes',
  };

  /// The columns of a device nobody named when a take declares it.
  static const _deviceDefaultColumns = {'label', 'numbering', 'sortKey'};

  /// Get the deterministic id of the device of [kind] at [ordinal] (0 for the first of its kind).
  static String deviceId(OcptRecordingDeviceKind kind, int ordinal) =>
      ocptRecordingDeviceId(kind, ordinal);

  /// Get the deterministic id of the microphone at [ordinal] of the recorder [deviceId].
  static String inputId(String deviceId, int ordinal) =>
      ocptDeterministicLinkId(tableName: 'recording_inputs', parentIds: [deviceId, '$ordinal']);

  /// Get the deterministic id of the reel [label] of the device [deviceId].
  static String loadId(String deviceId, String label) => ocptMediaLoadId(deviceId, label);

  /// Get the deterministic id of the line of the device [deviceId] on the take [takeId].
  static String lineId(String takeId, String deviceId) => ocptTakeMediaLineId(takeId, deviceId);

  /// Read the live devices of [kind], in the order the crew sees them.
  static Future<List<OcptRecordingDeviceRow>> liveDevices(
    OcptProjectDatabase database,
    OcptRecordingDeviceKind kind,
  ) =>
      (database.select(database.ocptRecordingDevicesTable)
            ..where((table) => table.isDeleted.equals(false) & table.kind.equals(kind.name))
            ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
          .get();

  /// Read the live cameras, in the order the crew sees them.
  static Future<List<OcptRecordingDeviceRow>> liveCameras(OcptProjectDatabase database) =>
      liveDevices(database, OcptRecordingDeviceKind.camera);

  /// Read the live lines of the live takes, leaving out the take [exceptTakeId] when it is given.
  static Future<List<OcptTakeMediaRow>> liveLines(
    OcptProjectDatabase database, {
    String? exceptTakeId,
  }) async {
    final query =
        database.select(database.ocptTakeMediaTable).join([
          innerJoin(
            database.ocptTakesTable,
            database.ocptTakesTable.id.equalsExp(database.ocptTakeMediaTable.takeId),
          ),
        ])..where(
          database.ocptTakeMediaTable.isDeleted.equals(false) &
              database.ocptTakesTable.isDeleted.equals(false),
        );
    final rows = await query.map((row) => row.readTable(database.ocptTakeMediaTable)).get();

    return [
      for (final row in rows)
        if (row.takeId != exceptTakeId) row,
    ];
  }

  /// Read when each live take was recorded, by the take's id.
  static Future<Map<String, DateTime>> recordedAtOfLiveTakes(OcptProjectDatabase database) async {
    final rows = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.isDeleted.equals(false))).get();

    return {for (final row in rows) row.id: row.recordedAt};
  }

  /// Give the reel [reelId] the shooting day [shootingDayId] when it has none: a reel mounted
  /// before any take wrote to it is born with no day, and takes the day of its first line. A reel
  /// that has a day, that is gone or that [shootingDayId] does not name is left as it is.
  static Future<void> claimReelDay({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String reelId,
    required String? shootingDayId,
  }) async {
    if (shootingDayId == null) {
      return;
    }

    final reel = await (database.select(
      database.ocptMediaLoadsTable,
    )..where((table) => table.id.equals(reelId))).getSingleOrNull();
    if (reel == null || reel.shootingDayId != null) {
      return;
    }

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptMediaLoadsTable,
      rowId: reelId,
      current: reel,
      next: reel.copyWith(shootingDayId: Value(shootingDayId)),
      stamps: stamps,
    );
  }

  /// Write the line of [deviceId] on [takeId], as a fresh line: unverified, with no verdict. The
  /// row of that id is rewritten when a deleted take left one behind. The reel it sits on takes the
  /// day of the take when it had none.
  ///
  /// With [isProposed] the line is what a take is born with, so nobody typed any of it: when no row
  /// exists yet its columns are stamped at the floor, and never beat what a person wrote there.
  static Future<void> writeFreshLine({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required String deviceId,
    required String? loadId,
    required String fileNumber,
    required String lens,
    required String? elementId,
    bool isProposed = false,
  }) async {
    final id = lineId(takeId, deviceId);
    final current = await (database.select(
      database.ocptTakeMediaTable,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    if (loadId != null) {
      final take = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals(takeId))).getSingleOrNull();
      await claimReelDay(
        database: database,
        stamps: stamps,
        reelId: loadId,
        shootingDayId: take?.shootingDayId,
      );
    }
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptTakeMediaTable,
      rowId: id,
      current: current,
      next: OcptTakeMediaRow(
        id: id,
        takeId: takeId,
        deviceId: deviceId,
        loadId: loadId,
        fileNumber: fileNumber,
        lens: lens,
        elementId: elementId,
        isVerified: false,
        verdict: OcptTakeVerdict.undecided,
        isDeleted: false,
      ),
      floorColumns: isProposed ? _lineDefaultColumns : const {},
      stamps: stamps,
    );
  }

  /// Write the reel [label] of the device [deviceId], opened on [shootingDayId] and sitting on the
  /// card [cardId] when it is given, and answer its id. A reel of that id that exists is brought
  /// back to life, and left as it is otherwise, except for its card, which [cardId] replaces, and
  /// for its day, which [shootingDayId] gives when it had none.
  ///
  /// With [isProposed] the reel is what a take opens, so nobody typed it: when no row exists yet
  /// its columns are stamped at the floor.
  static Future<String> writeLoad({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String deviceId,
    required String label,
    required String? shootingDayId,
    String? cardId,
    bool isProposed = false,
  }) async {
    final id = loadId(deviceId, label);
    final current = await (database.select(
      database.ocptMediaLoadsTable,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptMediaLoadsTable,
      rowId: id,
      current: current,
      next:
          current?.copyWith(
            isDeleted: false,
            cardId: Value(cardId ?? current.cardId),
            shootingDayId: Value(current.shootingDayId ?? shootingDayId),
          ) ??
          OcptMediaLoadRow(
            id: id,
            deviceId: deviceId,
            label: label,
            cardId: cardId,
            shootingDayId: shootingDayId,
            mountedAt: DateTime.now().toUtc(),
            offloadedBy: '',
            backupCount: 0,
            notes: '',
            isDeleted: false,
          ),
      floorColumns: isProposed ? _loadDefaultColumns : const {},
      stamps: stamps,
    );

    return id;
  }

  /// Read the live reels of the device [deviceId].
  static Future<List<OcptMediaLoad>> liveLoadsOf(
    OcptProjectDatabase database,
    String deviceId,
  ) async {
    final rows = await (database.select(
      database.ocptMediaLoadsTable,
    )..where((table) => table.deviceId.equals(deviceId) & table.isDeleted.equals(false))).get();

    return [for (final row in rows) OcptMediaLoad.fromRow(row)];
  }

  /// Move the line [line] of the device [device] to the reel [reelLabel], opened on the day of
  /// [take] and sitting on the card [cardId] when it is given, and make it unverified again.
  ///
  /// A camera's number restarts at the first clip of a reel unless [fileNumber] says otherwise; a
  /// recorder's never resets with its folder.
  static Future<void> moveLineToReel({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptTakeMediaRow line,
    required OcptRecordingDeviceRow device,
    required OcptTakeRow take,
    required String reelLabel,
    String? cardId,
    String? fileNumber,
  }) async {
    final loadId = await writeLoad(
      database: database,
      stamps: stamps,
      deviceId: device.id,
      label: reelLabel,
      shootingDayId: take.shootingDayId,
      cardId: cardId,
    );
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptTakeMediaTable,
      rowId: line.id,
      current: line,
      next: line.copyWith(
        loadId: Value(loadId),
        fileNumber:
            fileNumber ??
            (device.kind == OcptRecordingDeviceKind.camera
                ? ocptRestartedFileNumber(line.fileNumber)
                : line.fileNumber),
        isVerified: false,
      ),
      stamps: stamps,
    );
  }

  /// Write a device of [kind] called [label] at [ordinal], with the sort key [sortKey], and answer
  /// its id. A device of that id that was deleted is brought back and named again.
  ///
  /// With [isProposed] the device is the one a take declares, so nobody named it: when no row
  /// exists yet its columns are stamped at the floor.
  static Future<String> writeDevice({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptRecordingDeviceKind kind,
    required int ordinal,
    required String label,
    required String sortKey,
    bool isProposed = false,
  }) async {
    final id = deviceId(kind, ordinal);
    final current = await (database.select(
      database.ocptRecordingDevicesTable,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptRecordingDevicesTable,
      rowId: id,
      current: current,
      next:
          current?.copyWith(label: label, isDeleted: false, sortKey: sortKey) ??
          OcptRecordingDeviceRow(
            id: id,
            kind: kind,
            label: label,
            numbering: OcptFileNumbering.sequential,
            sortKey: sortKey,
            isDeleted: false,
          ),
      floorColumns: isProposed ? _deviceDefaultColumns : const {},
      stamps: stamps,
    );

    return id;
  }

  /// Get the sort key a device added after [devices], the live ones of its kind, takes.
  static String sortKeyAfter(List<OcptRecordingDeviceRow> devices) =>
      ocptFractionalKeyBetween(before: devices.isEmpty ? null : devices.last.sortKey);

  /// Get the first ordinal of the devices of [kind] whose id no row holds yet, live or deleted.
  static Future<int> freeDeviceOrdinal(
    OcptProjectDatabase database,
    OcptRecordingDeviceKind kind,
  ) async {
    final rows = await (database.select(
      database.ocptRecordingDevicesTable,
    )..where((table) => table.kind.equals(kind.name))).get();
    final taken = {for (final row in rows) row.id};
    var ordinal = 0;
    while (taken.contains(deviceId(kind, ordinal))) {
      ordinal++;
    }

    return ordinal;
  }

  /// Get the first ordinal of the microphones of the recorder [recorderId] whose id no row holds
  /// yet, live or deleted.
  static Future<int> freeInputOrdinal(OcptProjectDatabase database, String recorderId) async {
    final rows = await (database.select(
      database.ocptRecordingInputsTable,
    )..where((table) => table.deviceId.equals(recorderId))).get();
    final taken = {for (final row in rows) row.id};
    var ordinal = 0;
    while (taken.contains(inputId(recorderId, ordinal))) {
      ordinal++;
    }

    return ordinal;
  }

  /// Write the microphone [inputId] of the recorder [deviceId], as a live row.
  static Future<void> writeInput({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String inputId,
    required String deviceId,
    required String label,
    required OcptMicKind kind,
    required String? roleId,
    required String sortKey,
  }) async {
    final current = await (database.select(
      database.ocptRecordingInputsTable,
    )..where((table) => table.id.equals(inputId))).getSingleOrNull();
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptRecordingInputsTable,
      rowId: inputId,
      current: current,
      next:
          current?.copyWith(
            label: label,
            kind: kind,
            roleId: Value(roleId),
            isDeleted: false,
            sortKey: current.isDeleted ? sortKey : current.sortKey,
          ) ??
          OcptRecordingInputRow(
            id: inputId,
            deviceId: deviceId,
            label: label,
            kind: kind,
            roleId: roleId,
            sortKey: sortKey,
            isDeleted: false,
          ),
      stamps: stamps,
    );
  }

  /// Bury every live line of the takes [takeIds]: a take owns the lines of its devices, and has no
  /// use of them once it is gone.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  static Future<void> tombstoneLinesOfTakes({
    required OcptProjectDatabase database,
    required List<String> takeIds,
    required OcptRowStampService? stamps,
  }) async {
    if (takeIds.isEmpty) {
      return;
    }

    final rows = await (database.select(
      database.ocptTakeMediaTable,
    )..where((table) => table.takeId.isIn(takeIds) & table.isDeleted.not())).get();
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeMediaTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }

  /// Read what a plan needs of the project to plan the lines of a take made on [shootingDayId]:
  /// the live devices, reels and lines, the ids of the devices ever declared, when each live take
  /// was recorded, and the date of the day.
  static Future<OcptMediaPlanBasis> readPlanBasis(
    OcptProjectDatabase database, {
    required String shootingDayId,
  }) async {
    final devices =
        await (database.select(database.ocptRecordingDevicesTable)
              ..where((table) => table.isDeleted.equals(false))
              ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
            .get();
    final deviceRows = await database.select(database.ocptRecordingDevicesTable).get();
    final loads = await (database.select(
      database.ocptMediaLoadsTable,
    )..where((table) => table.isDeleted.equals(false))).get();
    final day = await (database.select(
      database.ocptShootingDaysTable,
    )..where((table) => table.id.equals(shootingDayId))).getSingleOrNull();
    final live = {for (final row in devices) row.id};

    return (
      media: OcptOnSetMedia(
        devices: [for (final row in devices) OcptRecordingDevice.fromRow(row)]
          ..sort((a, b) => a.kind.index.compareTo(b.kind.index)),
        loads: [for (final row in loads) OcptMediaLoad.fromRow(row)],
        lines: [for (final row in await liveLines(database)) OcptTakeMedia.fromRow(row)],
        deletedDeviceIds: {
          for (final row in deviceRows)
            if (!live.contains(row.id)) row.id,
        },
      ),
      recordedAtByTakeId: await recordedAtOfLiveTakes(database),
      dayDate: day?.date,
      now: DateTime.now().toUtc(),
    );
  }

  /// Write the rows of [steps], planned for a take, inside the caller's transaction.
  ///
  /// With [isProposed] they are what a take is born with, so nobody typed them: the columns of a
  /// row created here are stamped at the floor.
  static Future<void> writePlanSteps({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required List<OcptMediaPlanStep> steps,
    bool isProposed = false,
  }) async {
    for (final step in steps) {
      switch (step) {
        case OcptPlannedDevice():
          await writeDevice(
            database: database,
            stamps: stamps,
            kind: step.kind,
            ordinal: step.ordinal,
            label: step.label,
            sortKey: step.sortKey,
            isProposed: isProposed,
          );
        case OcptPlannedLoad():
          await writeLoad(
            database: database,
            stamps: stamps,
            deviceId: step.deviceId,
            label: step.label,
            shootingDayId: step.shootingDayId,
            cardId: step.cardId,
            isProposed: isProposed,
          );
        case OcptPlannedLine():
          await writeFreshLine(
            database: database,
            stamps: stamps,
            takeId: step.takeId,
            deviceId: step.deviceId,
            loadId: step.loadId,
            fileNumber: step.fileNumber,
            lens: step.lens,
            elementId: step.elementId,
            isProposed: isProposed,
          );
      }
    }
  }

  /// Give the take [takeId] the lines of the sound recorders, declaring the first recorder when the
  /// project has none, inside the caller's transaction. A sound-only take ([isSoundOnly]) is given
  /// recorder lines alone, and consumes the next number of each recorder like any take with sound.
  static Future<void> prefillRecorders({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required int takeNumber,
    required String shootingDayId,
    required String slateCode,
    bool isSoundOnly = false,
    bool isProposed = false,
  }) async {
    final plan = ocptPlanRecorderLines(
      basis: await readPlanBasis(database, shootingDayId: shootingDayId),
      takeId: takeId,
      takeNumber: takeNumber,
      shootingDayId: shootingDayId,
      slateCode: slateCode,
      isSoundOnly: isSoundOnly,
    );
    await writePlanSteps(
      database: database,
      stamps: stamps,
      steps: plan.steps,
      isProposed: isProposed,
    );
  }

  /// Write the line of the sound recorder [recorder] on the take [takeId], inside the caller's
  /// transaction: in the folder of the take's day, numbered after its last line (or `0001` when it
  /// has none), or named after the slate when the recorder numbers that way.
  static Future<void> writeRecorderLine({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptRecordingDeviceRow recorder,
    required String takeId,
    required int takeNumber,
    required String shootingDayId,
    required String slateCode,
  }) async {
    final plan = ocptPlanRecorderLine(
      basis: await readPlanBasis(database, shootingDayId: shootingDayId),
      recorder: OcptRecordingDevice.fromRow(recorder),
      takeId: takeId,
      takeNumber: takeNumber,
      shootingDayId: shootingDayId,
      slateCode: slateCode,
    );
    await writePlanSteps(database: database, stamps: stamps, steps: plan.steps);
  }

  /// Write the line of the camera [camera] on the take [takeId], inside the caller's transaction:
  /// after [proposed] (the line it had before) when it is given, and as its first one otherwise.
  static Future<void> writeCameraLine({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptRecordingDeviceRow camera,
    required String takeId,
    required int takeNumber,
    required String shootingDayId,
    required String slateCode,
    OcptProposedMediaLine? proposed,
  }) async {
    final basis = await readPlanBasis(database, shootingDayId: shootingDayId);
    final device = OcptRecordingDevice.fromRow(camera);
    final plan = proposed == null
        ? ocptPlanFirstCameraLine(
            basis: basis,
            camera: device,
            takeId: takeId,
            takeNumber: takeNumber,
            shootingDayId: shootingDayId,
            slateCode: slateCode,
          )
        : ocptPlanCameraLine(
            basis: basis,
            proposed: proposed,
            camera: device,
            takeId: takeId,
            shootingDayId: shootingDayId,
          );
    await writePlanSteps(database: database, stamps: stamps, steps: plan.steps);
  }

  /// Get the number that follows the file the reel [reelId] was last written with, among the live
  /// lines of the takes other than [exceptTakeId], or null when no line is on that reel.
  static Future<String?> numberAfterLastFileOf(
    OcptProjectDatabase database,
    String reelId, {
    required String exceptTakeId,
  }) async {
    final recordedAt = await recordedAtOfLiveTakes(database);

    return ocptNumberAfterLastFileOf(
      lines: [
        for (final row in await liveLines(database, exceptTakeId: exceptTakeId))
          OcptTakeMedia.fromRow(row),
      ],
      reelId: reelId,
      recordedAtOf: (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}
