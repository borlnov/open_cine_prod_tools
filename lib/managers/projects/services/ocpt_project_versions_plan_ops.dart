// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_table_restore_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version_payload.dart';

/// The part of a restore that writes the production's plan back: its milestones, tasks and who
/// takes them on.
abstract final class OcptProjectVersionsPlanOps {
  /// Write the plan of [payload] over the one of [database], inside the transaction of the restore
  /// of a version, which calls it once the people are back.
  static Future<void> restorePlan({
    required OcptProjectDatabase database,
    required OcptProjectVersionPayload payload,
    required OcptRowStampService? stamps,
  }) async {
    await OcptProjectVersionsTableRestoreOps.restoreTable(
      database: database,
      table: database.ocptMilestonesTable,
      payloadRows: payload.milestones,
      rowIdOf: (row) => row.id,
      tombstonedOf: (row) => row.copyWith(isDeleted: true),
      stamps: stamps,
    );
    await OcptProjectVersionsTableRestoreOps.restoreTable(
      database: database,
      table: database.ocptTasksTable,
      payloadRows: payload.tasks,
      rowIdOf: (row) => row.id,
      tombstonedOf: (row) => row.copyWith(isDeleted: true),
      stamps: stamps,
    );
    await OcptProjectVersionsTableRestoreOps.restoreTable(
      database: database,
      table: database.ocptTaskAssigneesTable,
      payloadRows: payload.taskAssignees,
      rowIdOf: (row) => row.id,
      tombstonedOf: (row) => row.copyWith(isDeleted: true),
      stamps: stamps,
    );
  }
}
