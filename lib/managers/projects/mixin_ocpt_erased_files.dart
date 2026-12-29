// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_document_opening_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erased_files_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// The files of erased people, removed from this device.
mixin MixinOcptErasedFiles {
  /// The service removing them.
  late final OcptErasedFilesService erasedFilesService = OcptErasedFilesService(
    logger: settingsLogger.createSubLogger(subCategory: 'erased_files'),
  );

  /// Get the project whose files are concerned, null when none is open.
  OcptOpenProjectModel? get currentProject;

  /// Get the logger the failures of a removal are written to, through a sub-logger.
  LogsHelper get settingsLogger;

  /// Get the service holding the copies of documents handed to the system.
  OcptDocumentOpeningService get documentOpeningService;

  /// Remove the files of erased people from beside the [currentProject], and the copies of its
  /// documents when some were: what a deletion, an opening and a restore call for.
  ///
  /// The working copy is read, never a previewed version. See [OcptErasedFilesService.sweep].
  @useResult
  Future<OcptDatabaseOutcome> sweepErasedFiles() async {
    final project = currentProject;
    if (project == null) {
      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
    }

    final swept = await erasedFilesService.sweep(
      database: project.fileDatabase,
      projectFilePath: project.path,
    );
    if (!swept.isError && (swept.value ?? false)) {
      await documentOpeningService.clear();
    }

    return OcptDatabaseOutcome(status: swept.status);
  }
}
