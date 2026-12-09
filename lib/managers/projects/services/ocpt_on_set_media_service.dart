// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_verification.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Reads and writes what the recording devices recorded of the takes: the cameras of the crew,
/// their reels, and the line of each camera on each take — its file number, whether the crew
/// verified it, and the opinion on its file.
///
/// A line is born with its take (`OcptOnSetService.createTake` proposes it), so this service only
/// changes what exists. **The opinion on a device's file is its own column and never the script
/// supervisor's verdict on the take**: nothing here touches `takes.result`.
class OcptOnSetMediaService extends AbsOcptService {
  /// Resolves the device id every stamp a write makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptOnSetMediaService({required super.logger, required this.deviceId});

  /// Get the live devices, their live reels and the live lines of every live take.
  @useResult
  Future<OcptDatabaseResult<OcptOnSetMedia>> loadMedia({required OcptProjectDatabase database}) =>
      guardResult("loadMedia", () async {
        final devices =
            await (database.select(database.ocptRecordingDevicesTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
                .get();
        final loads =
            await (database.select(database.ocptMediaLoadsTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.mountedAt)]))
                .get();
        final lines = await OcptTakeMediaOps.liveLines(database);

        return OcptOnSetMedia(
          devices: [for (final row in devices) OcptRecordingDevice.fromRow(row)],
          loads: [for (final row in loads) OcptMediaLoad.fromRow(row)],
          lines: [for (final row in lines) OcptTakeMedia.fromRow(row)],
        );
      });

  /// Write [fileNumber] as the number of the file the device [deviceId] recorded on the take
  /// [takeId]. A line whose number is verified is left alone: the lock must be opened first.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setFileNumber({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required String fileNumber,
  }) => guardOutcome(
    "setFileNumber",
    () => _updateLine(
      "setFileNumber",
      database,
      takeId,
      deviceId,
      (row) => row.isVerified ? row : row.copyWith(fileNumber: fileNumber),
    ),
  );

  /// Write [verdict] as the opinion on the file the device [deviceId] recorded on the take
  /// [takeId]. It is not the script supervisor's verdict, which this never touches.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setVerdict({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required OcptTakeVerdict verdict,
  }) => guardOutcome(
    "setVerdict",
    () => _updateLine(
      "setVerdict",
      database,
      takeId,
      deviceId,
      (row) => row.copyWith(verdict: verdict),
    ),
  );

  /// Write [lens] as the lens mounted on the device [deviceId] for the take [takeId].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setLens({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required String lens,
  }) => guardOutcome(
    "setLens",
    () => _updateLine("setLens", database, takeId, deviceId, (row) => row.copyWith(lens: lens)),
  );

  /// Verify the number of the line of [deviceId] on [takeId], and answer the ids of the earlier,
  /// unverified lines of the same device on the same reel that were verified with it, in one
  /// transaction ([ocptLinesVerifiedWith]). The answer is null when no line was verified.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<List<String>>> verifyLine({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
  }) => guardResult("verifyLine", () async {
    if (database.refusesUserWrite("verifyLine")) {
      return null;
    }

    return database.transaction<List<String>?>(() async {
      final line = await _liveLine(database, takeId, deviceId);
      if (line == null || line.isVerified) {
        return null;
      }

      final recordedAt = await OcptTakeMediaOps.recordedAtOfLiveTakes(database);
      final lines = [
        for (final row in await OcptTakeMediaOps.liveLines(database)) OcptTakeMedia.fromRow(row),
      ];
      final alongside = ocptLinesVerifiedWith(
        line: OcptTakeMedia.fromRow(line),
        lines: lines,
        recordedAtOf: (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
      await _writeVerified(database, [line.id, ...alongside.map((other) => other.id)], true);

      return [for (final other in alongside) other.id];
    });
  });

  /// Write whether the lines [lineIds] are verified, in one transaction: un-verifying one line, or
  /// taking a verification back together with the lines it carried along.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setLinesVerified({
    required OcptProjectDatabase database,
    required List<String> lineIds,
    required bool isVerified,
  }) => guardOutcome("setLinesVerified", () async {
    if (database.refusesUserWrite("setLinesVerified")) {
      return;
    }

    await database.transaction(() => _writeVerified(database, lineIds, isVerified));
  });

  /// Carry the correction of a number on to the lines that follow it: move the number of every
  /// later line of the device [deviceId] on the same reel as the line on [takeId] by [offset],
  /// verified or not, and put them all back to unverified. Answers how many lines were moved.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<int>> shiftLaterNumbers({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required int offset,
  }) => guardResult("shiftLaterNumbers", () async {
    if (database.refusesUserWrite("shiftLaterNumbers")) {
      return null;
    }

    return database.transaction<int?>(() async {
      final line = await _liveLine(database, takeId, deviceId);
      if (line == null) {
        return null;
      }

      final recordedAt = await OcptTakeMediaOps.recordedAtOfLiveTakes(database);
      final lines = [
        for (final row in await OcptTakeMediaOps.liveLines(database)) OcptTakeMedia.fromRow(row),
      ];
      final later = ocptLaterLinesOnSameReel(
        line: OcptTakeMedia.fromRow(line),
        lines: lines,
        recordedAtOf: (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
      final stamps = await OcptRowStampService.seed(
        database: database,
        deviceId: await this.deviceId(),
      );
      for (final other in later) {
        final current = await (database.select(
          database.ocptTakeMediaTable,
        )..where((table) => table.id.equals(other.id))).getSingle();
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptTakeMediaTable,
          rowId: other.id,
          current: current,
          next: current.copyWith(
            fileNumber: ocptShiftTrailingNumber(current.fileNumber, offset),
            isVerified: false,
          ),
          stamps: stamps,
        );
      }
      await stamps.flush(database);

      return later.length;
    });
  });

  /// Open a new reel for the device [deviceId] on the take [takeId]: the line moves to the reel
  /// [reelLabel] (opened on the day of the take), its number restarts at the first clip of a reel
  /// and is unverified again.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> startNewReel({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required String reelLabel,
  }) => guardOutcome("startNewReel", () async {
    if (database.refusesUserWrite("startNewReel")) {
      return;
    }

    await database.transaction(() async {
      final line = await _liveLine(database, takeId, deviceId);
      final take = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals(takeId))).getSingleOrNull();
      if (line == null || take == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(
        database: database,
        deviceId: await this.deviceId(),
      );
      final loadId = await OcptTakeMediaOps.writeLoad(
        database: database,
        stamps: stamps,
        deviceId: deviceId,
        label: reelLabel,
        shootingDayId: take.shootingDayId,
      );
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeMediaTable,
        rowId: line.id,
        current: line,
        next: line.copyWith(
          loadId: Value(loadId),
          fileNumber: ocptRestartedFileNumber(line.fileNumber),
          isVerified: false,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Give the take [takeId] a line for the camera [deviceId] that is already known to the project
  /// but has none on this take: its reel and lens are those of its last line, its number the one
  /// that follows, or the first clip of a first reel when it has recorded nothing yet.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> addCameraToTake({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
  }) => guardOutcome("addCameraToTake", () async {
    if (database.refusesUserWrite("addCameraToTake")) {
      return;
    }

    await database.transaction(() async {
      await _addLine(database, takeId, deviceId);
    });
  });

  /// Declare a new camera called [label] and give the take [takeId] a line for it, on a first reel
  /// at the first clip. A camera is a position of the set, not a body: the name is all it needs.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> createCamera({
    required OcptProjectDatabase database,
    required String takeId,
    required String label,
  }) => guardOutcome("createCamera", () async {
    if (database.refusesUserWrite("createCamera")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      final cameras = await OcptTakeMediaOps.liveCameras(database);
      final newId = await OcptTakeMediaOps.writeCamera(
        database: database,
        stamps: stamps,
        ordinal: await OcptTakeMediaOps.freeCameraOrdinal(database),
        label: label,
        sortKey: OcptTakeMediaOps.sortKeyAfter(cameras),
      );
      await stamps.flush(database);
      await _addLine(database, takeId, newId);
    });
  });

  /// Rename the device [deviceId] to [label]: the name holds for the whole project, the takes
  /// already recorded included.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> renameDevice({
    required OcptProjectDatabase database,
    required String deviceId,
    required String label,
  }) => guardOutcome("renameDevice", () async {
    if (database.refusesUserWrite("renameDevice")) {
      return;
    }

    await database.transaction(() async {
      final current =
          await (database.select(database.ocptRecordingDevicesTable)
                ..where((table) => table.id.equals(deviceId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(
        database: database,
        deviceId: await this.deviceId(),
      );
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptRecordingDevicesTable,
        rowId: deviceId,
        current: current,
        next: current.copyWith(label: label),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Take the device [deviceId] off the take [takeId]: its line is buried, and the number typed in
  /// it is lost.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> removeFromTake({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
  }) => guardOutcome(
    "removeFromTake",
    () => _updateLine(
      "removeFromTake",
      database,
      takeId,
      deviceId,
      (row) => row.copyWith(isDeleted: true),
    ),
  );

  /// Delete the device [deviceId], and answer whether it was: a device that has live lines on
  /// some take is kept, since burying it would orphan them.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<bool>> deleteDevice({
    required OcptProjectDatabase database,
    required String deviceId,
  }) => guardResult("deleteDevice", () async {
    if (database.refusesUserWrite("deleteDevice")) {
      return null;
    }

    return database.transaction<bool?>(() async {
      final current =
          await (database.select(database.ocptRecordingDevicesTable)
                ..where((table) => table.id.equals(deviceId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (current == null) {
        return false;
      }

      final lines = await OcptTakeMediaOps.liveLines(database);
      if (lines.any((line) => line.deviceId == deviceId)) {
        return false;
      }

      final stamps = await OcptRowStampService.seed(
        database: database,
        deviceId: await this.deviceId(),
      );
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptRecordingDevicesTable,
        rowId: deviceId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
      await stamps.flush(database);

      return true;
    });
  });

  /// Read the live line of [deviceId] on [takeId], or null when there is none.
  Future<OcptTakeMediaRow?> _liveLine(
    OcptProjectDatabase database,
    String takeId,
    String deviceId,
  ) =>
      (database.select(database.ocptTakeMediaTable)..where(
            (table) =>
                table.takeId.equals(takeId) &
                table.deviceId.equals(deviceId) &
                table.isDeleted.equals(false),
          ))
          .getSingleOrNull();

  /// Rewrite the live line of [deviceId] on [takeId] as [change] makes it, stamping what changed.
  /// A line that is gone is left alone.
  Future<void> _updateLine(
    String operation,
    OcptProjectDatabase database,
    String takeId,
    String deviceId,
    OcptTakeMediaRow Function(OcptTakeMediaRow row) change,
  ) async {
    if (database.refusesUserWrite(operation)) {
      return;
    }

    await database.transaction(() async {
      final current = await _liveLine(database, takeId, deviceId);
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(
        database: database,
        deviceId: await this.deviceId(),
      );
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeMediaTable,
        rowId: current.id,
        current: current,
        next: change(current),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  }

  /// Write whether the lines [lineIds] are verified, inside the caller's transaction.
  Future<void> _writeVerified(
    OcptProjectDatabase database,
    List<String> lineIds,
    bool isVerified,
  ) async {
    final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
    for (final id in lineIds) {
      final current = await (database.select(
        database.ocptTakeMediaTable,
      )..where((table) => table.id.equals(id) & table.isDeleted.equals(false))).getSingleOrNull();
      if (current == null) {
        continue;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeMediaTable,
        rowId: id,
        current: current,
        next: current.copyWith(isVerified: isVerified),
        stamps: stamps,
      );
    }
    await stamps.flush(database);
  }

  /// Give the take [takeId] a line for [deviceId], inside the caller's transaction, unless it has
  /// one: see [addCameraToTake] for what it holds.
  Future<void> _addLine(OcptProjectDatabase database, String takeId, String deviceId) async {
    final take = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.id.equals(takeId) & table.isDeleted.equals(false))).getSingleOrNull();
    final device =
        await (database.select(database.ocptRecordingDevicesTable)
              ..where((table) => table.id.equals(deviceId) & table.isDeleted.equals(false)))
            .getSingleOrNull();
    if (take == null ||
        device == null ||
        device.kind != OcptRecordingDeviceKind.camera ||
        await _liveLine(database, takeId, deviceId) != null) {
      return;
    }

    final recordedAt = await OcptTakeMediaOps.recordedAtOfLiveTakes(database);
    final own = [
      for (final row in await OcptTakeMediaOps.liveLines(database, exceptTakeId: takeId))
        if (row.deviceId == deviceId) OcptTakeMedia.fromRow(row),
    ];
    final stamps = await OcptRowStampService.seed(
      database: database,
      deviceId: await this.deviceId(),
    );
    final proposed = ocptProposeMediaLines(
      lines: own,
      recordedAtOf: (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      numberingOf: {deviceId: device.numbering},
    );
    if (proposed.isNotEmpty) {
      await OcptTakeMediaOps.writeFreshLine(
        database: database,
        stamps: stamps,
        takeId: takeId,
        deviceId: deviceId,
        loadId: proposed.first.loadId,
        fileNumber: proposed.first.fileNumber,
        lens: proposed.first.lens,
      );
    } else {
      final loadId = await OcptTakeMediaOps.writeLoad(
        database: database,
        stamps: stamps,
        deviceId: deviceId,
        label: ocptFirstReelLabel(device.label),
        shootingDayId: take.shootingDayId,
      );
      await OcptTakeMediaOps.writeFreshLine(
        database: database,
        stamps: stamps,
        takeId: takeId,
        deviceId: deviceId,
        loadId: loadId,
        fileNumber: ocptFirstClipNumber,
        lens: '',
      );
    }
    await stamps.flush(database);
  }
}
