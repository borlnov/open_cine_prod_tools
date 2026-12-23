// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Keep the name of the open project in step with the changes a sync session applied.
///
/// Stateless: the projects manager is reached through `readNameAgain`, so this file imports
/// neither it nor the sync manager that calls it.
abstract final class OcptAppliedProjectNameOps {
  /// Get [changes] once the open project has read its name again, when they carry a rename
  /// (`project_names`): whoever is told of them next then finds the new name on the open project.
  ///
  /// [readNameAgain] reads the name again; a name that cannot be read again is logged and the
  /// changes are handed on all the same.
  static Future<OcptAppliedChanges> withNameRead({
    required OcptAppliedChanges changes,
    required Future<OcptDatabaseOutcome> Function() readNameAgain,
    required LogsHelper logger,
  }) async {
    if (!changes.tableNames.contains('project_names')) {
      return changes;
    }

    String? failure;
    try {
      final read = await readNameAgain();
      if (read.isError) {
        failure = "${read.extraInfo}";
      }
    } catch (error) {
      failure = "${error.runtimeType}";
    }

    if (failure != null) {
      logger.w("The name of the project could not be read again: $failure");
    }

    return changes;
  }
}
