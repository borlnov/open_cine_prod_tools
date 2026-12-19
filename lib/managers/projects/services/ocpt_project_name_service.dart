// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_effective_project_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Read and write the name of a project: the name it was created with (`project_info.name`, local
/// to each replica and never rewritten) and the one a person gave it since (`project_names`, one
/// synchronised row that reaches every device of the team).
///
/// {@macro open_cine_prod_tools.tombstones}
class OcptProjectNameService extends AbsOcptService {
  /// Resolves the device id every stamp [rename] makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptProjectNameService({required super.logger, required this.deviceId});

  /// Get the name [database]'s project goes by ([ocptEffectiveProjectName]), or null when the file
  /// holds no `project_info` row to have been created with.
  @useResult
  Future<OcptDatabaseResult<String>> loadName({required OcptProjectDatabase database}) =>
      guardResult("loadName", () async {
        final info = await database.select(database.ocptProjectInfoTable).getSingleOrNull();
        if (info == null) {
          return null;
        }

        final renamed = await _loadRow(database);

        return ocptEffectiveProjectName(creationName: info.name, renamed: renamed);
      });

  /// Give the project of [database] the name [name], for the whole team.
  ///
  /// [name] is trimmed first; a blank result writes nothing, and nor does a name the project
  /// already goes by. The row is written with its stamps in one transaction, and a row that was
  /// deleted is brought back.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> rename({
    required OcptProjectDatabase database,
    required String name,
  }) => guardOutcome("rename", () async {
    if (database.refusesUserWrite("rename")) {
      return;
    }

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      return;
    }

    await database.transaction(() async {
      final info = await database.select(database.ocptProjectInfoTable).getSingleOrNull();
      final current = await _loadRow(database);
      final effectiveName = ocptEffectiveProjectName(
        creationName: info?.name ?? '',
        renamed: current,
      );
      if (effectiveName == trimmedName) {
        return;
      }

      final id = rowId();
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptProjectNamesTable,
        rowId: id,
        current: current,
        next:
            current?.copyWith(name: trimmedName, isDeleted: false) ??
            OcptProjectNameRow(id: id, name: trimmedName, isDeleted: false),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Get the one `project_names` row, deleted or not, or null when none was ever written.
  Future<OcptProjectNameRow?> _loadRow(OcptProjectDatabase database) => (database.select(
    database.ocptProjectNamesTable,
  )..where((table) => table.id.equals(rowId()))).getSingleOrNull();

  /// Get the deterministic id of the one `project_names` row.
  static String rowId() => ocptDeterministicLinkId(tableName: 'project_names', parentIds: const []);
}
