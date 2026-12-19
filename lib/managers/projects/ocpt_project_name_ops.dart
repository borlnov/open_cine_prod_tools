// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Rename the open project, and read its name again when it arrived from another device.
///
/// Stateless: the open project itself is the manager's state, which these methods read through
/// `currentProject` and publish again through `onRenamed`.
abstract final class OcptProjectNameOps {
  /// Give the open project the name [name], for the whole team, and publish it under that name.
  ///
  /// [name] is trimmed; a blank one, a name the file already holds (the service compares with the
  /// file, not with the name on screen, which may be behind it), and a call while no project is
  /// open or a version is being previewed write nothing and answer `ok`.
  @useResult
  static Future<OcptDatabaseOutcome> rename({
    required String name,
    required OcptOpenProjectModel? Function() currentProject,
    required void Function(OcptOpenProjectModel project) onRenamed,
    required OcptProjectNameService projectNameService,
    required OcptPropertiesManager propertiesManager,
    required LogsHelper logger,
  }) async {
    final project = currentProject();
    final trimmedName = name.trim();
    if (project == null || trimmedName.isEmpty) {
      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
    }
    if (project.isReadOnly) {
      logger.w("The project can't be renamed while a version is being previewed");
      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
    }

    final written = await projectNameService.rename(database: project.database, name: trimmedName);
    if (written.isError) {
      return written;
    }

    await _publish(
      path: project.path,
      name: trimmedName,
      currentProject: currentProject,
      onRenamed: onRenamed,
      propertiesManager: propertiesManager,
      logger: logger,
    );

    return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
  }

  /// Read the name of the open project again from its file, and publish the project under it when
  /// it changed. Does nothing when no project is open or the name is the one on screen.
  ///
  /// The name is read from [OcptOpenProjectModel.fileDatabase], where the sync session applied it,
  /// so a version being previewed stays on screen with the new name.
  @useResult
  static Future<OcptDatabaseOutcome> refresh({
    required OcptOpenProjectModel? Function() currentProject,
    required void Function(OcptOpenProjectModel project) onRenamed,
    required OcptProjectNameService projectNameService,
    required OcptPropertiesManager propertiesManager,
    required LogsHelper logger,
  }) async {
    final project = currentProject();
    if (project == null) {
      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
    }

    final read = await projectNameService.loadName(database: project.fileDatabase);
    if (read.isError) {
      return OcptDatabaseOutcome(status: read.status, extraInfo: read.extraInfo);
    }

    final name = read.value;
    if (name != null && name != project.name) {
      await _publish(
        path: project.path,
        name: name,
        currentProject: currentProject,
        onRenamed: onRenamed,
        propertiesManager: propertiesManager,
        logger: logger,
      );
    }

    return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
  }

  /// Publish the project at [path] under [name], if it is still the open one, and carry the name to
  /// its recent-projects entry. A recent entry that cannot be written is logged and left: the
  /// project's own name is already written.
  static Future<void> _publish({
    required String path,
    required String name,
    required OcptOpenProjectModel? Function() currentProject,
    required void Function(OcptOpenProjectModel project) onRenamed,
    required OcptPropertiesManager propertiesManager,
    required LogsHelper logger,
  }) async {
    final open = currentProject();
    if (open == null || open.path != path) {
      return;
    }

    onRenamed(open.renamed(name));

    try {
      await propertiesManager.updateRecentProjectName(path: path, name: name);
    } catch (error, stackTrace) {
      logger.w(
        "The recent entry of a renamed project could not be updated: ${error.runtimeType}",
        null,
        stackTrace,
      );
    }
  }
}
