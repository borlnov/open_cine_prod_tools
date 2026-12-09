// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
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

  /// Get the deterministic id of the reel [label] of the device [deviceId].
  static String loadId(String deviceId, String label) =>
      ocptDeterministicLinkId(tableName: 'media_loads', parentIds: [deviceId, label]);

  /// Get the deterministic id of the line of the device [deviceId] on the take [takeId].
  static String lineId(String takeId, String deviceId) =>
      ocptDeterministicLinkId(tableName: 'take_media', parentIds: [takeId, deviceId]);

  /// Read the live cameras, in the order the crew sees them.
  static Future<List<OcptRecordingDeviceRow>> liveCameras(OcptProjectDatabase database) =>
      (database.select(database.ocptRecordingDevicesTable)
            ..where(
              (table) =>
                  table.isDeleted.equals(false) &
                  table.kind.equals(OcptRecordingDeviceKind.camera.name),
            )
            ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
          .get();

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

  /// Write the line of [deviceId] on [takeId], as a fresh line: unverified, with no verdict. The
  /// row of that id is rewritten when a deleted take left one behind.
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

  /// Write the reel [label] of the device [deviceId], opened on [shootingDayId], and answer its id.
  /// A reel of that id that exists is brought back to life, and left as it is otherwise.
  static Future<String> writeLoad({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String deviceId,
    required String label,
    required String? shootingDayId,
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
          current?.copyWith(isDeleted: false) ??
          OcptMediaLoadRow(
            id: id,
            deviceId: deviceId,
            label: label,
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

  /// Write a camera called [label] at [ordinal], with the sort key [sortKey], and answer its id. A
  /// camera of that id that was deleted is brought back and named again.
  static Future<String> writeCamera({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required int ordinal,
    required String label,
    required String sortKey,
  }) async {
    final id = deviceId(OcptRecordingDeviceKind.camera, ordinal);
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
            kind: OcptRecordingDeviceKind.camera,
            label: label,
            numbering: OcptFileNumbering.sequential,
            sortKey: sortKey,
            isDeleted: false,
          ),
      stamps: stamps,
    );

    return id;
  }

  /// Get the sort key a camera added after [cameras] takes.
  static String sortKeyAfter(List<OcptRecordingDeviceRow> cameras) =>
      ocptFractionalKeyBetween(before: cameras.isEmpty ? null : cameras.last.sortKey);

  /// Get the first ordinal of the cameras whose id no row holds yet, live or deleted.
  static Future<int> freeCameraOrdinal(OcptProjectDatabase database) async {
    final rows = await (database.select(
      database.ocptRecordingDevicesTable,
    )..where((table) => table.kind.equals(OcptRecordingDeviceKind.camera.name))).get();
    final taken = {for (final row in rows) row.id};
    var ordinal = 0;
    while (taken.contains(deviceId(OcptRecordingDeviceKind.camera, ordinal))) {
      ordinal++;
    }

    return ordinal;
  }

  /// Give the new take [takeId], made on [shootingDayId], the lines it is born with, inside the
  /// caller's transaction: one per camera that had a line on the previous take, or the first
  /// camera alone while no take has any.
  ///
  /// The take must not be written yet when this is called, or its own lines must not exist: the
  /// previous take is read among every other live take.
  static Future<void> prefillTake({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required String takeId,
    required String? shootingDayId,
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
    );
    if (proposed.isNotEmpty) {
      for (final line in proposed) {
        await writeFreshLine(
          database: database,
          stamps: stamps,
          takeId: takeId,
          deviceId: line.deviceId,
          loadId: line.loadId,
          fileNumber: line.fileNumber,
          lens: line.lens,
        );
      }
      return;
    }

    // No take has a line: the first camera of the project, A, is the one to record.
    final first = cameras.isEmpty ? null : cameras.first;
    final firstId =
        first?.id ??
        await writeCamera(
          database: database,
          stamps: stamps,
          ordinal: await freeCameraOrdinal(database),
          label: 'A',
          sortKey: sortKeyAfter(cameras),
        );
    final label = first?.label ?? 'A';
    final loads =
        await (database.select(database.ocptMediaLoadsTable)
              ..where((table) => table.deviceId.equals(firstId) & table.isDeleted.equals(false))
              ..orderBy([(table) => OrderingTerm.desc(table.mountedAt)]))
            .get();
    final reelId = loads.isEmpty
        ? await writeLoad(
            database: database,
            stamps: stamps,
            deviceId: firstId,
            label: ocptFirstReelLabel(label),
            shootingDayId: shootingDayId,
          )
        : loads.first.id;
    await writeFreshLine(
      database: database,
      stamps: stamps,
      takeId: takeId,
      deviceId: firstId,
      loadId: reelId,
      fileNumber: ocptFirstClipNumber,
      lens: '',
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
}
