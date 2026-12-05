// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// The names the devices of a shared project go by (`sync_devices`): this replica writes its own
/// when a session starts and when its person changes it, and reads everyone's.
///
/// A device's row is written by that device alone, so two replicas never write the same one.
class OcptSyncDeviceService extends AbsOcptService {
  /// Class constructor
  const OcptSyncDeviceService({required super.logger});

  /// Load the name of every device of [database] that has one, by device id.
  @useResult
  Future<OcptDatabaseResult<Map<String, String>>> loadNames({
    required OcptProjectDatabase database,
  }) => guardResult("loadNames", () async {
    final rows = await (database.select(
      database.ocptSyncDevicesTable,
    )..where((table) => table.isDeleted.not())).get();

    return {
      for (final row in rows)
        if (row.displayName.isNotEmpty) row.deviceId: row.displayName,
    };
  });

  /// Write [name] as the name of the device [deviceId] in [database], stamped as that device's own
  /// edit, unless the row already says so. A blank [name] clears the name written before, and a
  /// device without a name keeps its presence label.
  @useResult
  Future<OcptDatabaseOutcome> writeOwnName({
    required OcptProjectDatabase database,
    required String deviceId,
    required String name,
  }) => guardOutcome("writeOwnName", () async {
    final trimmed = name.trim();

    await database.transaction(() async {
      final current = await (database.select(
        database.ocptSyncDevicesTable,
      )..where((table) => table.deviceId.equals(deviceId))).getSingleOrNull();
      // A blank name is written too, over a name written before: the others stop showing it. A
      // device that never had one writes nothing.
      if ((current == null && trimmed.isEmpty) ||
          (current != null && current.displayName == trimmed && !current.isDeleted)) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptSyncDevicesTable,
        rowId: deviceId,
        current: current,
        next: OcptSyncDeviceRow(deviceId: deviceId, displayName: trimmed, isDeleted: false),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });
}
