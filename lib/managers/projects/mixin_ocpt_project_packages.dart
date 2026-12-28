// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_export_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_import_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_report.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';

/// The portable packages of the projects: what a package would leave out, writing one and reading
/// one, none of which needs a project to be open.
mixin MixinOcptProjectPackages {
  /// Get the service reading and writing the packages.
  OcptProjectPackageService get projectPackageService;

  /// Get the version of the running build, which a package carries.
  String get appVersion;

  /// Get the preferences holding this device's id.
  OcptPropertiesManager get recentProjectsStore;

  /// Stat every file the project stored at [projectFilePath] references, without writing
  /// anything.
  ///
  /// The question a package export asks before it writes: a referenced file that is gone does not
  /// block the export, but it is never skipped silently. Returns null when that file cannot be read
  /// as a project at all.
  ///
  /// Takes a path rather than reading the current project because both doors into this share it: a
  /// project open in the workspace passes its own path, a project card on the home page passes the
  /// path it lists, and neither needs the project to be open.
  Future<OcptProjectPackagePreflight?> scanProjectPackageAssets({
    required String projectFilePath,
  }) async => projectPackageService.scanAssets(
    projectFilePath: projectFilePath,
    deviceId: await recentProjectsStore.loadOrCreateDeviceId(),
    joinedProjects: await recentProjectsStore.loadJoinedProjects(),
  );

  /// Write the project stored at [projectFilePath] out as a portable package at [packageFilePath],
  /// and report what travelled.
  ///
  /// [projectName] is the display name the package carries, resolved by the caller — from
  /// the current project for an open project, from the recent entry for a card on the home page.
  ///
  /// **The project file is only ever read**, and it is never migrated on the way out: a package
  /// carries the database at whatever schema version it is in, and it is the importing build's own
  /// gate that states a migration. Nothing here needs a project to be open, and nothing here
  /// touches the one that is.
  Future<ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageExportReport>>
  exportProjectPackage({
    required String projectFilePath,
    required String projectName,
    required String packageFilePath,
  }) async => projectPackageService.writePackage(
    projectFilePath: projectFilePath,
    packageFilePath: packageFilePath,
    projectName: projectName,
    appVersion: appVersion,
    exportedAt: DateTime.now(),
    deviceId: await recentProjectsStore.loadOrCreateDeviceId(),
    joinedProjects: await recentProjectsStore.loadJoinedProjects(),
  );

  /// Unpack the package at [packageFilePath] into a new folder inside [parentDirectoryPath], and
  /// report what landed. A [parentDirectoryPath] that is already an empty folder named after the
  /// project is filled directly instead, so the person who picked it is not given the same folder
  /// twice.
  ///
  /// **It does not open the project it just unpacked.** The `.ocpt` this writes may be at any
  /// schema version — a package carries the database exactly as it was exported, unmigrated (see
  /// [exportProjectPackage]) — so the caller goes through the same gate every other door into a
  /// project file does: `OcptProjectsManager.probeProjectFile` then `openProject`, which is what
  /// states a migration for a package built by an older build rather than one silently happening as
  /// a side effect of importing it.
  ///
  /// A folder of the project's name already there refuses the import, or with [numberIfTaken] has
  /// it land in a numbered folder beside it.
  Future<ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageImportReport>>
  importProjectPackage({
    required String packageFilePath,
    required String parentDirectoryPath,
    bool numberIfTaken = false,
  }) async {
    final read = await projectPackageService.readPackage(
      packageFilePath: packageFilePath,
      parentDirectoryPath: parentDirectoryPath,
      numberIfTaken: numberIfTaken,
    );
    // A project unpacked where a joined one stood is not that one.
    final imported = read.value;
    if (imported != null) {
      await recentProjectsStore.forgetJoinedProjectPath(imported.projectFilePath);
    }

    return read;
  }
}
