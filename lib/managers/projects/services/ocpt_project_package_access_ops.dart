// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:sqlite3/sqlite3.dart';

/// Read which referenced files a package may take off a project database opened without drift.
abstract final class OcptProjectPackageAccessOps {
  /// Get which files this device may read for the rows of [database], the project file at
  /// [projectFilePath]: restricted when it is or was shared, or with [restrictsAddresses].
  static OcptReferencedFileAccess accessOf(
    Database database, {
    required String projectFilePath,
    required String deviceId,
    required OcptJoinedProjects joinedProjects,
    bool restrictsAddresses = false,
  }) {
    final projectIds = [
      if (_hasTable(database, "sync_pairings"))
        for (final row in database.select("SELECT project_id FROM sync_pairings"))
          row["project_id"] as String?,
    ];
    final screenplayIds = [
      if (_hasTable(database, "screenplays"))
        for (final row in database.select("SELECT id FROM screenplays")) row["id"] as String,
    ];
    final isJoined = [null, ...projectIds].any(
      (projectId) => joinedProjects.contains(
        projectFilePath: projectFilePath,
        projectId: projectId,
        screenplayIds: screenplayIds,
      ),
    );
    final isRestricted =
        restrictsAddresses ||
        ["sync_pairings", "sync_relay_cursors"].any(
          (table) =>
              _hasTable(database, table) &&
              database.select("SELECT 1 FROM $table LIMIT 1").isNotEmpty,
        );
    final stamps = isRestricted && !isJoined && _hasTable(database, "row_field_versions")
        ? database.select(
            "SELECT row_id, device_id FROM row_field_versions "
            "WHERE table_name = 'assets' AND column_name = 'path'",
          )
        : const <Row>[];

    return OcptReferencedFileAccess(
      projectFilePath: projectFilePath,
      deviceId: deviceId,
      isRestricted: isRestricted,
      isJoined: isJoined,
      pathAuthors: {
        for (final stamp in stamps) stamp["row_id"] as String: stamp["device_id"] as String,
      },
    );
  }

  /// Tell whether [database] holds a table called [name].
  static bool _hasTable(Database database, String name) => database.select(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    [name],
  ).isNotEmpty;
}
