// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_active_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Reads and writes what the on-set mode keeps of the shoot itself: today the shot being shot on
/// each shooting day (`active_shots`).
///
/// A shot's own status (validated, to redo) is not written here: it is the shot list's column, and
/// `OcptShotListService.updateShot` writes it, so the shot list and the schedule follow without
/// anything else to tell.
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
}
