// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_adoption_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// The files the open project still references on this device, which the app copies for itself.
mixin MixinOcptReferencedFiles {
  /// The service making the copies, one for the life of the manager so that runs go one at a time.
  late final OcptReferencedFileAdoptionService referencedFileAdoptionService =
      OcptReferencedFileAdoptionService(
        logger: settingsLogger.createSubLogger(subCategory: 'referenced_files'),
        deviceId: recentProjectsStore.loadOrCreateDeviceId,
        joinedProjects: recentProjectsStore.loadJoinedProjects,
      );

  /// Get the project whose files are concerned, null when none is open.
  OcptOpenProjectModel? get currentProject;

  /// Get the logger the failures of a copy are written to, through a sub-logger.
  LogsHelper get settingsLogger;

  /// Get the preferences holding this device's id and the projects it joined.
  OcptPropertiesManager get recentProjectsStore;

  /// Copy the files the [currentProject] still references into files the app owns, and answer
  /// the ids of the assets copied, each also told to [onAdopted] once its row is written.
  ///
  /// The project file is written, even while a version is previewed. The run stops once that
  /// project is closed. See [OcptReferencedFileAdoptionService.adopt].
  @useResult
  Future<OcptDatabaseResult<List<String>>> adoptReferencedFiles({
    void Function(String assetId)? onAdopted,
  }) async {
    final project = currentProject;
    if (project == null) {
      return const OcptDatabaseResult(status: OcptDatabaseStatus.ok, value: []);
    }

    final database = project.fileDatabase;

    return referencedFileAdoptionService.adopt(
      database: database,
      projectFilePath: project.path,
      isStillOpen: () => identical(currentProject?.fileDatabase, database),
      onAdopted: onAdopted,
    );
  }
}
