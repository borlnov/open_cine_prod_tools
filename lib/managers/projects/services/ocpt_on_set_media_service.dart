// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_database_outcome_abort.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_media_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_mic_wearer.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_input.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_verification.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Reads and writes what the recording devices recorded of the takes: the cameras and sound
/// recorders of the crew, the microphones of a recorder, their reels (a recorder's are its day
/// folders), and the line of each device on each take — its file number, whether the crew verified
/// it, and the opinion on its file.
///
/// A line is born with its take (`OcptOnSetService.createTake` proposes it), so this service only
/// changes what exists. **The opinion on a device's file is its own column and never the script
/// supervisor's verdict on the take**: nothing here touches `takes.result`.
class OcptOnSetMediaService extends AbsOcptService {
  /// Resolves the device id every stamp a write makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptOnSetMediaService({required super.logger, required this.deviceId});

  /// Get the live devices, their live reels, the live microphones of the recorders, the live roles
  /// that may wear one, the live cards, whether the crew tracks their offload and the live lines of
  /// every live take. The cameras come before the recorders, each kind in its own order.
  @useResult
  Future<OcptDatabaseResult<OcptOnSetMedia>> loadMedia({required OcptProjectDatabase database}) =>
      guardResult("loadMedia", () async {
        final deviceRows = await database.select(database.ocptRecordingDevicesTable).get();
        final devices =
            await (database.select(database.ocptRecordingDevicesTable)
                    ..where((table) => table.isDeleted.equals(false))
                    ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
                  .get()
              ..sort((a, b) => a.kind.index.compareTo(b.kind.index));
        final loads =
            await (database.select(database.ocptMediaLoadsTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.mountedAt)]))
                .get();
        final inputs =
            await (database.select(database.ocptRecordingInputsTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
                .get();
        final roles =
            await (database.select(database.ocptRolesTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
                .get();
        final lines = await OcptTakeMediaOps.liveLines(database);
        final cards =
            await (database.select(database.ocptMediaCardsTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
                .get();
        final settings = await (database.select(
          database.ocptOnSetSettingsTable,
        )..where((table) => table.isDeleted.equals(false))).get();

        return OcptOnSetMedia(
          devices: [for (final row in devices) OcptRecordingDevice.fromRow(row)],
          loads: [for (final row in loads) OcptMediaLoad.fromRow(row)],
          lines: [for (final row in lines) OcptTakeMedia.fromRow(row)],
          inputs: [for (final row in inputs) OcptRecordingInput.fromRow(row)],
          wearers: [for (final row in roles) OcptMicWearer(roleId: row.id, name: row.name)],
          cards: [for (final row in cards) OcptMediaCard.fromRow(row)],
          tracksMediaOffload: settings.any((row) => row.tracksMediaOffload),
          deletedDeviceIds: {
            for (final row in deviceRows)
              if (row.isDeleted) row.id,
          },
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

  /// Write the element [elementId] as the camera body of the device [deviceId] for the take
  /// [takeId], or none when it is null. The other takes keep their own.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setCameraBody({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required String? elementId,
  }) => guardOutcome(
    "setCameraBody",
    () => _updateLine(
      "setCameraBody",
      database,
      takeId,
      deviceId,
      (row) => row.copyWith(elementId: Value(elementId)),
    ),
  );

  /// Create an element through [create] and write it as the camera body of [deviceId] on [takeId],
  /// in one transaction, so that no element is left behind when it could not be mounted.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> mountNewCameraBody({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required Future<OcptDatabaseResult<String>> Function() create,
  }) => guardOutcome("mountNewCameraBody", () async {
    if (database.refusesUserWrite("mountNewCameraBody")) {
      return;
    }

    await database.transaction(() async {
      final line = await _liveLine(database, takeId, deviceId);
      final created = line == null ? null : await create();
      final elementId = created?.value;
      if (elementId == null) {
        await Future.value(const OcptDatabaseOutcome(status: OcptDatabaseStatus.databaseError))
            .okOrAbort();
      }

      await setCameraBody(
        database: database,
        takeId: takeId,
        deviceId: deviceId,
        elementId: elementId,
      ).okOrAbort();
    });
  });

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
      final device = await _liveDevice(database, deviceId);
      if (line == null || device == null || line.isVerified) {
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
        acrossReels: device.kind == OcptRecordingDeviceKind.soundRecorder,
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
  /// later line of the device [deviceId] on the same reel as the line on [takeId] (on any of its
  /// day folders for a sound recorder, whose number runs on across them) by [offset], verified or
  /// not, and put them all back to unverified. Answers how many lines were moved.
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
      final device = await _liveDevice(database, deviceId);
      if (line == null || device == null) {
        return null;
      }

      // A device that names its files after the slate is never shifted: the name follows the shot
      // and the take.
      if (device.numbering == OcptFileNumbering.slate) {
        return 0;
      }

      final recordedAt = await OcptTakeMediaOps.recordedAtOfLiveTakes(database);
      final lines = [
        for (final row in await OcptTakeMediaOps.liveLines(database)) OcptTakeMedia.fromRow(row),
      ];
      final later = ocptLaterLinesInSequence(
        line: OcptTakeMedia.fromRow(line),
        lines: lines,
        recordedAtOf: (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        acrossReels: device.kind == OcptRecordingDeviceKind.soundRecorder,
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
  /// [reelLabel] (opened on the day of the take) and is unverified again. A camera's number
  /// restarts at the first clip of a reel; a recorder's never resets with its folder.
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
      final device = await _liveDevice(database, deviceId);
      final take = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals(takeId))).getSingleOrNull();
      if (line == null || take == null || device == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(
        database: database,
        deviceId: await this.deviceId(),
      );
      await OcptTakeMediaOps.moveLineToReel(
        database: database,
        stamps: stamps,
        line: line,
        device: device,
        take: take,
        reelLabel: reelLabel,
      );
      await stamps.flush(database);
    });
  });

  /// Give the take [takeId] a line for the camera [deviceId] that is already known to the project
  /// but has none on this take: its reel, lens and camera body are those of its last line, its
  /// number the one that follows, or the first clip of a first reel when it has recorded nothing
  /// yet.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> addCameraToTake({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    String slateCode = '',
  }) => guardOutcome("addCameraToTake", () async {
    if (database.refusesUserWrite("addCameraToTake")) {
      return;
    }

    await database.transaction(() async {
      await _addLine(database, takeId, deviceId, slateCode: slateCode);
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
    String slateCode = '',
  }) => guardOutcome("createCamera", () async {
    if (database.refusesUserWrite("createCamera")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      final cameras = await OcptTakeMediaOps.liveCameras(database);
      final newId = await OcptTakeMediaOps.writeDevice(
        database: database,
        stamps: stamps,
        kind: OcptRecordingDeviceKind.camera,
        ordinal: await OcptTakeMediaOps.freeDeviceOrdinal(database, OcptRecordingDeviceKind.camera),
        label: label,
        sortKey: OcptTakeMediaOps.sortKeyAfter(cameras),
      );
      await stamps.flush(database);
      await _addLine(database, takeId, newId, slateCode: slateCode);
    });
  });

  /// Give the take [takeId] a line for the sound recorder [deviceId] that is already known to the
  /// project but has none on this take: its folder is the one of the take's day, its number the one
  /// that follows its last line (or `0001`), or the slate's when it names its files that way
  /// ([slateCode] is the code of the take's shot).
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> addRecorderToTake({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required String slateCode,
  }) => guardOutcome("addRecorderToTake", () async {
    if (database.refusesUserWrite("addRecorderToTake")) {
      return;
    }

    await database.transaction(() async {
      await _addLine(database, takeId, deviceId, slateCode: slateCode);
    });
  });

  /// Declare a new sound recorder called [label] and give the take [takeId] a line for it.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> createRecorder({
    required OcptProjectDatabase database,
    required String takeId,
    required String label,
    required String slateCode,
  }) => guardOutcome("createRecorder", () async {
    if (database.refusesUserWrite("createRecorder")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      final recorders = await OcptTakeMediaOps.liveDevices(
        database,
        OcptRecordingDeviceKind.soundRecorder,
      );
      final newId = await OcptTakeMediaOps.writeDevice(
        database: database,
        stamps: stamps,
        kind: OcptRecordingDeviceKind.soundRecorder,
        ordinal: await OcptTakeMediaOps.freeDeviceOrdinal(
          database,
          OcptRecordingDeviceKind.soundRecorder,
        ),
        label: label,
        sortKey: OcptTakeMediaOps.sortKeyAfter(recorders),
      );
      await stamps.flush(database);
      await _addLine(database, takeId, newId, slateCode: slateCode);
    });
  });

  /// Write [numbering] as the way the device [deviceId] names its next files, and re-propose the
  /// number of its line on the take [takeId] the way it now numbers, unless that number was
  /// verified. The lines of the other takes are left as they are: the new way holds from the next
  /// take on. [slateCode] is the code of the take's shot.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setNumbering({
    required OcptProjectDatabase database,
    required String takeId,
    required String deviceId,
    required OcptFileNumbering numbering,
    required String slateCode,
  }) => guardOutcome("setNumbering", () async {
    if (database.refusesUserWrite("setNumbering")) {
      return;
    }

    await database.transaction(() async {
      final device = await _liveDevice(database, deviceId);
      if (device == null) {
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
        current: device,
        next: device.copyWith(numbering: numbering),
        stamps: stamps,
      );

      final line = await _liveLine(database, takeId, deviceId);
      final take = await (database.select(
        database.ocptTakesTable,
      )..where((table) => table.id.equals(takeId))).getSingleOrNull();
      if (line != null && take != null && !line.isVerified) {
        final recordedAt = await OcptTakeMediaOps.recordedAtOfLiveTakes(database);
        final last = _lastLineOf([
          for (final row in await OcptTakeMediaOps.liveLines(database, exceptTakeId: takeId))
            if (row.deviceId == deviceId) OcptTakeMedia.fromRow(row),
        ], recordedAt);
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptTakeMediaTable,
          rowId: line.id,
          current: line,
          next: line.copyWith(
            fileNumber: ocptProposedFileNumber(
              numbering: numbering,
              lastNumber: last?.fileNumber,
              slateNumber: ocptSlateFileNumber(shotCode: slateCode, takeNumber: take.takeNumber),
              firstNumber: device.kind == OcptRecordingDeviceKind.camera
                  ? ocptFirstClipNumber
                  : ocptFirstRecorderFileNumber,
            ),
          ),
          stamps: stamps,
        );
      }
      await stamps.flush(database);
    });
  });

  /// Write whether the take [takeId] has sound. Without sound, the lines of its sound recorders are
  /// buried, so that no recorder counts the take; with sound again, they are recreated as a fresh
  /// take would get them, proposed and unverified. It touches that take only. [slateCode] is the
  /// code of the take's shot.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> setTakeHasSound({
    required OcptProjectDatabase database,
    required String takeId,
    required bool hasSound,
    required String slateCode,
  }) => guardOutcome("setTakeHasSound", () async {
    if (database.refusesUserWrite("setTakeHasSound")) {
      return;
    }

    await database.transaction(() async {
      final take =
          await (database.select(database.ocptTakesTable)
                ..where((table) => table.id.equals(takeId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (take == null || take.isMos == !hasSound) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakesTable,
        rowId: takeId,
        current: take,
        next: take.copyWith(isMos: !hasSound),
        stamps: stamps,
      );
      if (hasSound) {
        await OcptTakeMediaOps.prefillRecorders(
          database: database,
          stamps: stamps,
          takeId: takeId,
          takeNumber: take.takeNumber,
          shootingDayId: take.shootingDayId,
          slateCode: slateCode,
        );
      } else {
        final recorderIds = {
          for (final recorder in await OcptTakeMediaOps.liveDevices(
            database,
            OcptRecordingDeviceKind.soundRecorder,
          ))
            recorder.id,
        };
        final lines = await (database.select(
          database.ocptTakeMediaTable,
        )..where((table) => table.takeId.equals(takeId) & table.isDeleted.not())).get();
        for (final line in lines) {
          if (!recorderIds.contains(line.deviceId)) {
            continue;
          }

          await OcptRowStampService.writeAndStamp(
            database: database,
            table: database.ocptTakeMediaTable,
            rowId: line.id,
            current: line,
            next: line.copyWith(isDeleted: true),
            stamps: stamps,
          );
        }
      }
      await stamps.flush(database);
    });
  });

  /// Write the microphone [inputId] of the recorder [recorderId] as it is typed: its [label], its
  /// [kind] and the role [roleId] wearing it (kept only for a lavalier). A null [inputId] declares
  /// a new microphone, after the recorder's others.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> saveInput({
    required OcptProjectDatabase database,
    required String recorderId,
    required String? inputId,
    required String label,
    required OcptMicKind kind,
    required String? roleId,
  }) => guardOutcome("saveInput", () async {
    if (database.refusesUserWrite("saveInput")) {
      return;
    }

    await database.transaction(() async {
      final recorder = await _liveDevice(database, recorderId);
      if (recorder == null || recorder.kind != OcptRecordingDeviceKind.soundRecorder) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      final siblings =
          await (database.select(database.ocptRecordingInputsTable)
                ..where(
                  (table) => table.deviceId.equals(recorderId) & table.isDeleted.equals(false),
                )
                ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
              .get();
      final id =
          inputId ??
          OcptTakeMediaOps.inputId(
            recorderId,
            await OcptTakeMediaOps.freeInputOrdinal(database, recorderId),
          );
      await OcptTakeMediaOps.writeInput(
        database: database,
        stamps: stamps,
        inputId: id,
        deviceId: recorderId,
        label: label,
        kind: kind,
        roleId: kind == OcptMicKind.lavalier ? roleId : null,
        sortKey: ocptFractionalKeyBetween(before: siblings.isEmpty ? null : siblings.last.sortKey),
      );
      await stamps.flush(database);
    });
  });

  /// Remove the microphone [inputId] from its recorder.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> removeInput({
    required OcptProjectDatabase database,
    required String inputId,
  }) => guardOutcome("removeInput", () async {
    if (database.refusesUserWrite("removeInput")) {
      return;
    }

    await database.transaction(() async {
      final current =
          await (database.select(database.ocptRecordingInputsTable)
                ..where((table) => table.id.equals(inputId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptRecordingInputsTable,
        rowId: inputId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
      await stamps.flush(database);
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
      // A recorder owns its microphones, which go with it.
      final inputs = await (database.select(
        database.ocptRecordingInputsTable,
      )..where((table) => table.deviceId.equals(deviceId) & table.isDeleted.not())).get();
      for (final input in inputs) {
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptRecordingInputsTable,
          rowId: input.id,
          current: input,
          next: input.copyWith(isDeleted: true),
          stamps: stamps,
        );
      }
      await stamps.flush(database);

      return true;
    });
  });

  /// Read the live device [deviceId], or null when it is gone.
  Future<OcptRecordingDeviceRow?> _liveDevice(OcptProjectDatabase database, String deviceId) =>
      (database.select(database.ocptRecordingDevicesTable)
            ..where((table) => table.id.equals(deviceId) & table.isDeleted.equals(false)))
          .getSingleOrNull();

  /// Get the line of [lines] whose take was recorded last, or null when there is none.
  OcptTakeMedia? _lastLineOf(List<OcptTakeMedia> lines, Map<String, DateTime> recordedAt) =>
      lines.isEmpty
      ? null
      : lines.reduce(
          (a, b) =>
              ocptTakeComesBefore(
                a.takeId,
                b.takeId,
                (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
              )
              ? b
              : a,
        );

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
  /// one: see [addCameraToTake] and [addRecorderToTake] for what it holds. [slateCode] is the code
  /// of the take's shot.
  Future<void> _addLine(
    OcptProjectDatabase database,
    String takeId,
    String deviceId, {
    required String slateCode,
  }) async {
    final take = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.id.equals(takeId) & table.isDeleted.equals(false))).getSingleOrNull();
    final device = await _liveDevice(database, deviceId);
    if (take == null || device == null || await _liveLine(database, takeId, deviceId) != null) {
      return;
    }

    final stamps = await OcptRowStampService.seed(
      database: database,
      deviceId: await this.deviceId(),
    );
    if (device.kind == OcptRecordingDeviceKind.soundRecorder) {
      await OcptTakeMediaOps.writeRecorderLine(
        database: database,
        stamps: stamps,
        recorder: device,
        takeId: takeId,
        takeNumber: take.takeNumber,
        shootingDayId: take.shootingDayId,
        slateCode: slateCode,
      );
      await stamps.flush(database);
      return;
    }

    final recordedAt = await OcptTakeMediaOps.recordedAtOfLiveTakes(database);
    final own = [
      for (final row in await OcptTakeMediaOps.liveLines(database, exceptTakeId: takeId))
        if (row.deviceId == deviceId) OcptTakeMedia.fromRow(row),
    ];
    final proposed = ocptProposeMediaLines(
      lines: own,
      recordedAtOf: (id) => recordedAt[id] ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      numberingOf: {deviceId: device.numbering},
      slateNumber: ocptSlateFileNumber(shotCode: slateCode, takeNumber: take.takeNumber),
    );
    await OcptTakeMediaOps.writeCameraLine(
      database: database,
      stamps: stamps,
      camera: device,
      takeId: takeId,
      takeNumber: take.takeNumber,
      shootingDayId: take.shootingDayId,
      slateCode: slateCode,
      proposed: proposed.firstOrNull,
    );
    await stamps.flush(database);
  }
}
