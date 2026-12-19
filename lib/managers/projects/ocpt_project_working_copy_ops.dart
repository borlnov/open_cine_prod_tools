// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_working_copy_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Measure the working copy of the open project against the versions it descends from.
///
/// Stateless: the page margins come from the app's preferences, which this class reaches through
/// `loadPageMargins`.
abstract final class OcptProjectWorkingCopyOps {
  /// Measure the working copy of [project] as [OcptProjectVersionsService.captureWorkingCopyState]
  /// does, or answer `ok` with no value when no project is open or a version is being previewed.
  ///
  /// A preview is refused because the measure reads [OcptOpenProjectModel.fileDatabase], the file
  /// underneath what the user is looking at. Margins that cannot be read are answered as a failure,
  /// with the type of what failed as its `extraInfo`.
  @useResult
  static Future<OcptDatabaseResult<OcptProjectWorkingCopyState>> capture({
    required OcptOpenProjectModel? project,
    required OcptProjectVersionsService projectVersionsService,
    required Future<FountainPageMargins> Function() loadPageMargins,
    required LogsHelper logger,
  }) async {
    if (project == null || project.isReadOnly) {
      return const OcptDatabaseResult(status: OcptDatabaseStatus.ok);
    }

    FountainPageMargins? pageMargins;
    OcptDatabaseResult<OcptProjectWorkingCopyState>? failure;
    try {
      pageMargins = await loadPageMargins();
    } catch (error, stackTrace) {
      logger.w(
        "A problem occurred when tried to read the page margins of a working copy capture: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
      failure = OcptDatabaseResult(
        status: OcptDatabaseStatus.databaseError,
        extraInfo: error.runtimeType,
      );
    }

    if (failure != null) {
      return failure;
    }

    return projectVersionsService.captureWorkingCopyState(
      database: project.fileDatabase,
      pageMargins: pageMargins!,
    );
  }
}
