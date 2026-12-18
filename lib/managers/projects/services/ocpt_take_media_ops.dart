// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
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
  /// Get the deterministic id of the device of [kind] at [ordinal] (0 for the first of its kind).
  static String deviceId(OcptRecordingDeviceKind kind, int ordinal) =>
      ocptDeterministicLinkId(tableName: 'recording_devices', parentIds: [kind.name, '$ordinal']);

  /// Get the deterministic id of the microphone at [ordinal] of the recorder [deviceId].
  static String inputId(String deviceId, int ordinal) =>
      ocptDeterministicLinkId(tableName: 'recording_inputs', parentIds: [deviceId, '$ordinal']);

  /// Get the deterministic id of the reel [label] of the device [deviceId].
  static String loadId(String deviceId, String label) =>
      ocptDeterministicLinkId(tableName: 'media_loads', parentIds: [deviceId, label]);

  /// Get the deterministic id of the line of the device [deviceId] on the take [takeId].
  static String lineId(String takeId, String deviceId) =>
      ocptDeterministicLinkId(tableName: 'take_media', parentIds: [takeId, deviceId]);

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
  static Future<void> writeFreshLine({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required String deviceId,
    required String? loadId,
    required String fileNumber,
    required String lens,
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
        isVerified: false,
        verdict: OcptTakeVerdict.undecided,
        isDeleted: false,
      ),
      stamps: stamps,
    );
  }

  /// Write the reel [label] of the device [deviceId], opened on [shootingDayId] and sitting on the
  /// card [cardId] when it is given, and answer its id. A reel of that id that exists is brought
  /// back to life, and left as it is otherwise, except for its card, which [cardId] replaces, and
  /// for its day, which [shootingDayId] gives when it had none.
  static Future<String> writeLoad({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String deviceId,
    required String label,
    required String? shootingDayId,
    String? cardId,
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

  /// Get the id of the reel the device [deviceId] goes on with once the reel it was on is
  /// offloaded, among its live reels [loads], which hold one at least: its latest reel when that
  /// one is still open, otherwise the following one, opened on [shootingDayId] with no card.
  ///
  /// [nextLabelOf] gives the label after another. A label a reel of the device already carries is
  /// passed over, since a reel number is never reused.
  static Future<String> reelAfterOffload({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String deviceId,
    required List<OcptMediaLoad> loads,
    required String shootingDayId,
    required String Function(String label) nextLabelOf,
  }) async {
    final latest = ocptLatestReel(loads)!;
    if (latest.offloadedAt == null) {
      return latest.id;
    }

    final label = ocptNextFreeReelLabel(
      latestLabel: latest.label,
      usedLabels: [for (final load in loads) load.label],
      nextLabelOf: nextLabelOf,
    );

    return writeLoad(
      database: database,
      stamps: stamps,
      deviceId: deviceId,
      label: label,
      shootingDayId: shootingDayId,
    );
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
  static Future<String> writeDevice({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptRecordingDeviceKind kind,
    required int ordinal,
    required String label,
    required String sortKey,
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

  /// Read the shooting day [dayId]'s date as the label of a recorder's day folder, or null when
  /// the day is not known.
  static Future<String?> dayFolderLabelOf(OcptProjectDatabase database, String dayId) async {
    final day = await (database.select(
      database.ocptShootingDaysTable,
    )..where((table) => table.id.equals(dayId))).getSingleOrNull();

    return day == null ? null : ocptDayFolderLabel(day.date);
  }

  /// Get the reel the device [deviceId] goes on with for a take when one was mounted since its last
  /// line: see [ocptReelMountedAfterLastLine]. The take [exceptTakeId] is not read, and [loads]
  /// are the live reels of the device.
  static Future<OcptMediaLoad?> reelMountedSinceLastLine({
    required OcptProjectDatabase database,
    required String deviceId,
    required String exceptTakeId,
    required List<OcptMediaLoad> loads,
  }) async {
    final recordedAt = await recordedAtOfLiveTakes(database);
    final own = [
      for (final row in await liveLines(database, exceptTakeId: exceptTakeId))
        if (row.deviceId == deviceId) row,
    ];
    final last = own.isEmpty
        ? null
        : own
              .map((row) => row.takeId)
              .reduce(
                (a, b) =>
                    ocptTakeComesBefore(
                      a,
                      b,
                      (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
                    )
                    ? b
                    : a,
              );

    return ocptReelMountedAfterLastLine(
      loads: loads,
      lastLineRecordedAt: last == null ? null : recordedAt[last],
    );
  }

  /// Get the number that follows the file the reel [reelId] was last written with, among the live
  /// lines of the takes other than [exceptTakeId], or null when no line is on that reel.
  static Future<String?> numberAfterLastFileOf(
    OcptProjectDatabase database,
    String reelId, {
    required String exceptTakeId,
  }) async {
    final onReel = [
      for (final row in await liveLines(database, exceptTakeId: exceptTakeId))
        if (row.loadId == reelId) OcptTakeMedia.fromRow(row),
    ];
    if (onReel.isEmpty) {
      return null;
    }

    final recordedAt = await recordedAtOfLiveTakes(database);
    final last = onReel.reduce(
      (a, b) =>
          ocptTakeComesBefore(
            a.takeId,
            b.takeId,
            (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          )
          ? b
          : a,
    );

    return ocptIncrementTrailingNumber(last.fileNumber);
  }

  /// Write the line [proposed] of the camera [camera] on the take [takeId], inside the caller's
  /// transaction, after the line the camera had before.
  ///
  /// The reel carries on, unless the camera was given another one since: a card mounted after the
  /// take of its last line sends the take to that reel, whose counter follows the last file on it
  /// (the first clip when it has none). Otherwise a reel that was offloaded is left behind: the
  /// card is out of the camera, so the take goes to the reel [reelAfterOffload] gives (`A003` gives
  /// `A004`), and its counter restarts at the first clip when the camera counts on.
  static Future<void> writeProposedCameraLine({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required OcptProposedMediaLine proposed,
    required OcptRecordingDeviceRow camera,
    required String shootingDayId,
  }) async {
    final loads = await liveLoadsOf(database, camera.id);
    final mounted = await reelMountedSinceLastLine(
      database: database,
      deviceId: camera.id,
      exceptTakeId: takeId,
      loads: loads,
    );
    final isSequential = camera.numbering == OcptFileNumbering.sequential;
    if (mounted != null && mounted.id != proposed.loadId) {
      await writeFreshLine(
        database: database,
        stamps: stamps,
        takeId: takeId,
        deviceId: camera.id,
        loadId: mounted.id,
        fileNumber: isSequential
            ? await numberAfterLastFileOf(database, mounted.id, exceptTakeId: takeId) ??
                  ocptRestartedFileNumber(proposed.fileNumber)
            : proposed.fileNumber,
        lens: proposed.lens,
      );

      return;
    }

    final reelIsClosed = loads.any(
      (load) => load.id == proposed.loadId && load.offloadedAt != null,
    );
    final loadId = reelIsClosed
        ? await reelAfterOffload(
            database: database,
            stamps: stamps,
            deviceId: camera.id,
            loads: loads,
            shootingDayId: shootingDayId,
            nextLabelOf: ocptNextReelLabel,
          )
        : proposed.loadId;
    await writeFreshLine(
      database: database,
      stamps: stamps,
      takeId: takeId,
      deviceId: camera.id,
      loadId: loadId,
      fileNumber: reelIsClosed && isSequential
          ? ocptRestartedFileNumber(proposed.fileNumber)
          : proposed.fileNumber,
      lens: proposed.lens,
    );
  }

  /// Write the line of the sound recorder [recorder] on the take [takeId], inside the caller's
  /// transaction: in the folder of the take's day, numbered after its last line (or `0001` when it
  /// has none), or named after the slate when the recorder numbers that way.
  ///
  /// The last line of the recorder is the one of the other takes recorded last, whichever shot it
  /// was on. A recorder that has a line on [takeId] already is left as it is. A sound-only take
  /// ([isSoundOnly]) has no slate: a recorder naming its files after it is proposed the prefix of
  /// its last number and the rest is left to type.
  static Future<void> writeRecorderLine({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptRecordingDeviceRow recorder,
    required String takeId,
    required int takeNumber,
    required String shootingDayId,
    required String slateCode,
    bool isSoundOnly = false,
  }) async {
    final recordedAt = await recordedAtOfLiveTakes(database);
    final own = [
      for (final row in await liveLines(database, exceptTakeId: takeId))
        if (row.deviceId == recorder.id) OcptTakeMedia.fromRow(row),
    ];
    final last = own.isEmpty
        ? null
        : own.reduce(
            (a, b) =>
                ocptTakeComesBefore(
                  a.takeId,
                  b.takeId,
                  (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
                )
                ? b
                : a,
          );
    final lastFolder = last?.loadId == null
        ? null
        : (await (database.select(
            database.ocptMediaLoadsTable,
          )..where((table) => table.id.equals(last!.loadId!))).getSingleOrNull())?.label;
    final dayLabel =
        await dayFolderLabelOf(database, shootingDayId) ?? ocptDayFolderLabel(DateTime.now());
    final proposed = ocptProposeRecorderLine(
      numbering: recorder.numbering,
      dayFolderLabel: dayLabel,
      lastFolderLabel: lastFolder,
      lastNumber: last?.fileNumber,
      slateNumber: isSoundOnly
          ? ocptSoundOnlySlatePrefix(last?.fileNumber)
          : ocptSlateFileNumber(shotCode: slateCode, takeNumber: takeNumber),
    );
    // A folder that was offloaded is closed: the next take opens the following one of the day.
    final recorderLoads = await liveLoadsOf(database, recorder.id);
    final loads = [
      for (final load in recorderLoads)
        if (ocptDayFolderBase(load.label) == dayLabel) load,
    ];
    final folderIsClosed =
        proposed.continuesFolder &&
        loads.any((load) => load.id == last?.loadId && load.offloadedAt != null);
    final mounted = await reelMountedSinceLastLine(
      database: database,
      deviceId: recorder.id,
      exceptTakeId: takeId,
      loads: recorderLoads,
    );
    final String folderId;
    if (mounted != null && ocptDayFolderBase(mounted.label) == dayLabel) {
      // A card mounted since the last take, in a folder of the take's day, is the one to go on.
      folderId = mounted.id;
    } else if (folderIsClosed) {
      folderId = await reelAfterOffload(
        database: database,
        stamps: stamps,
        deviceId: recorder.id,
        loads: loads,
        shootingDayId: shootingDayId,
        nextLabelOf: ocptNextDayFolderLabel,
      );
    } else if (proposed.continuesFolder && last?.loadId != null) {
      folderId = last!.loadId!;
    } else {
      // The day changed since a card was mounted: when nothing was recorded in its folder yet, the
      // folder of the new day takes the card over.
      final card = mounted != null && !await _hasLiveLine(database, mounted.id, takeId)
          ? mounted.cardId
          : null;
      folderId = await writeLoad(
        database: database,
        stamps: stamps,
        deviceId: recorder.id,
        label: proposed.folderLabel,
        shootingDayId: shootingDayId,
        cardId: card,
      );
    }
    await writeFreshLine(
      database: database,
      stamps: stamps,
      takeId: takeId,
      deviceId: recorder.id,
      loadId: folderId,
      fileNumber: proposed.fileNumber,
      lens: '',
    );
  }

  /// Give the new take [takeId], number [takeNumber] of the shot coded [slateCode] and made on
  /// [shootingDayId], the lines it is born with, inside the caller's transaction.
  ///
  /// **Cameras** get one line each if they had one on the previous take, or the first camera alone
  /// while no take has any. **Sound recorders** get a line each when the take [hasSound], and none
  /// when it has not: a take without sound leaves the counter of a recorder where it was. A
  /// recorder follows the take with sound recorded last that had a line of one, so a recorder
  /// taken off a take comes back with the next; while the project has no recorder, the first take
  /// with sound declares the first, "Son".
  ///
  /// The take must not be written yet when this is called, or its own lines must not exist: the
  /// previous take is read among every other live take.
  static Future<void> prefillTake({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required int takeNumber,
    required String shootingDayId,
    required String slateCode,
    required bool hasSound,
  }) async {
    await _prefillCameras(
      database: database,
      stamps: stamps,
      takeId: takeId,
      takeNumber: takeNumber,
      shootingDayId: shootingDayId,
      slateCode: slateCode,
    );
    if (hasSound) {
      await prefillRecorders(
        database: database,
        stamps: stamps,
        takeId: takeId,
        takeNumber: takeNumber,
        shootingDayId: shootingDayId,
        slateCode: slateCode,
      );
    }
  }

  /// Give the take [takeId] the lines of the sound recorders (see [prefillTake]), declaring the
  /// first recorder when the project has none. A sound-only take ([isSoundOnly]) is given recorder
  /// lines alone, and consumes the next number of each recorder like any take with sound.
  static Future<void> prefillRecorders({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required int takeNumber,
    required String shootingDayId,
    required String slateCode,
    bool isSoundOnly = false,
  }) async {
    var recorders = await liveDevices(database, OcptRecordingDeviceKind.soundRecorder);
    if (recorders.isEmpty) {
      final bornId = await writeDevice(
        database: database,
        stamps: stamps,
        kind: OcptRecordingDeviceKind.soundRecorder,
        ordinal: await freeDeviceOrdinal(database, OcptRecordingDeviceKind.soundRecorder),
        label: ocptFirstRecorderLabel,
        sortKey: sortKeyAfter(recorders),
      );
      recorders = [
        (await (database.select(
          database.ocptRecordingDevicesTable,
        )..where((table) => table.id.equals(bornId))).getSingle()),
      ];
    }

    final recorderIds = {for (final recorder in recorders) recorder.id};
    final lines = [
      for (final line in await liveLines(database, exceptTakeId: takeId))
        if (recorderIds.contains(line.deviceId)) OcptTakeMedia.fromRow(line),
    ];
    final followed = <String>{};
    if (lines.isNotEmpty) {
      final recordedAt = await recordedAtOfLiveTakes(database);
      final previousTakeId = lines
          .map((line) => line.takeId)
          .reduce(
            (a, b) =>
                ocptTakeComesBefore(
                  a,
                  b,
                  (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
                )
                ? b
                : a,
          );
      followed.addAll([
        for (final line in lines)
          if (line.takeId == previousTakeId) line.deviceId,
      ]);
    }

    for (final recorder in recorders) {
      if (followed.isNotEmpty && !followed.contains(recorder.id)) {
        continue;
      }

      await writeRecorderLine(
        database: database,
        stamps: stamps,
        recorder: recorder,
        takeId: takeId,
        takeNumber: takeNumber,
        shootingDayId: shootingDayId,
        slateCode: slateCode,
        isSoundOnly: isSoundOnly,
      );
    }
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

  /// Tell whether a live line of a take other than [exceptTakeId] sits on the reel [reelId].
  static Future<bool> _hasLiveLine(
    OcptProjectDatabase database,
    String reelId,
    String exceptTakeId,
  ) async =>
      (await liveLines(database, exceptTakeId: exceptTakeId)).any((line) => line.loadId == reelId);

  /// Give the new take [takeId] the lines of the cameras (see [prefillTake]).
  static Future<void> _prefillCameras({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required int takeNumber,
    required String shootingDayId,
    required String slateCode,
  }) async {
    final cameras = await liveCameras(database);
    final cameraIds = {for (final camera in cameras) camera.id};
    final lines = [
      for (final line in await liveLines(database, exceptTakeId: takeId))
        if (cameraIds.contains(line.deviceId)) OcptTakeMedia.fromRow(line),
    ];
    final recordedAt = await recordedAtOfLiveTakes(database);
    final rank = {for (var index = 0; index < cameras.length; index++) cameras[index].id: index};
    lines.sort((a, b) => rank[a.deviceId]!.compareTo(rank[b.deviceId]!));

    final proposed = ocptProposeMediaLines(
      lines: lines,
      recordedAtOf: (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      numberingOf: {for (final camera in cameras) camera.id: camera.numbering},
      slateNumber: ocptSlateFileNumber(shotCode: slateCode, takeNumber: takeNumber),
    );
    if (proposed.isNotEmpty) {
      for (final line in proposed) {
        await writeProposedCameraLine(
          database: database,
          stamps: stamps,
          takeId: takeId,
          proposed: line,
          camera: cameras.firstWhere((camera) => camera.id == line.deviceId),
          shootingDayId: shootingDayId,
        );
      }
      return;
    }

    // No take has a line: the first camera of the project, A, is the one to record.
    final first = cameras.isEmpty ? null : cameras.first;
    final firstId =
        first?.id ??
        await writeDevice(
          database: database,
          stamps: stamps,
          kind: OcptRecordingDeviceKind.camera,
          ordinal: await freeDeviceOrdinal(database, OcptRecordingDeviceKind.camera),
          label: 'A',
          sortKey: sortKeyAfter(cameras),
        );
    final label = first?.label ?? 'A';
    final loads = await liveLoadsOf(database, firstId);
    final mounted = await reelMountedSinceLastLine(
      database: database,
      deviceId: firstId,
      exceptTakeId: takeId,
      loads: loads,
    );
    final reelId = mounted != null
        ? mounted.id
        : loads.isEmpty
        ? await writeLoad(
            database: database,
            stamps: stamps,
            deviceId: firstId,
            label: ocptFirstReelLabel(label),
            shootingDayId: shootingDayId,
          )
        : await reelAfterOffload(
            database: database,
            stamps: stamps,
            deviceId: firstId,
            loads: loads,
            shootingDayId: shootingDayId,
            nextLabelOf: ocptNextReelLabel,
          );
    await writeFreshLine(
      database: database,
      stamps: stamps,
      takeId: takeId,
      deviceId: firstId,
      loadId: reelId,
      fileNumber: first?.numbering == OcptFileNumbering.slate
          ? ocptSlateFileNumber(shotCode: slateCode, takeNumber: takeNumber)
          : ocptFirstClipNumber,
      lens: '',
    );
  }
}
