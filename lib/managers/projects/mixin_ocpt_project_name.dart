// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_name_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// The name the open project goes by, given to it and read again from its file.
///
/// The file name is not touched by any of it: moving the project is what changes that.
mixin MixinOcptProjectName {
  /// Get the project whose name is concerned, null when none is open.
  OcptOpenProjectModel? get currentProject;

  /// Get the logger the failures of the name are written to.
  LogsHelper get settingsLogger;

  /// Get the service reading and writing the name.
  OcptProjectNameService get projectNameService;

  /// Get the preferences holding the recent-projects entries the name is carried to.
  OcptPropertiesManager get recentProjectsStore;

  /// Publish [project] as the open one, under the name it now goes by.
  @protected
  void publishRenamedProject(OcptOpenProjectModel project);

  /// Publish [project] as the open one, under the name the open project goes by *now* when it is
  /// the same project, since [project] may have been taken before a long operation during which a
  /// rename arrived.
  @protected
  void publishKeepingOpenName(OcptOpenProjectModel project) {
    final open = currentProject;
    publishRenamedProject(
      open != null && open.path == project.path && open.name != project.name
          ? project.renamed(open.name)
          : project,
    );
  }

  /// Give the [currentProject] the name [name], for the whole team, and publish it under that name.
  /// The recent-projects entry takes the name in place.
  ///
  /// See [OcptProjectNameOps.rename] for what is written and what is refused.
  @useResult
  Future<OcptDatabaseOutcome> renameCurrentProject(String name) => OcptProjectNameOps.rename(
    name: name,
    currentProject: () => currentProject,
    onRenamed: publishRenamedProject,
    projectNameService: projectNameService,
    propertiesManager: recentProjectsStore,
    logger: settingsLogger,
  );

  /// Read the name of the [currentProject] again from its file, publishing the project under it
  /// when it changed: what a rename received from another device makes of the name on screen.
  ///
  /// See [OcptProjectNameOps.refresh].
  @useResult
  Future<OcptDatabaseOutcome> refreshCurrentProjectName() => OcptProjectNameOps.refresh(
    currentProject: () => currentProject,
    onRenamed: publishRenamedProject,
    projectNameService: projectNameService,
    propertiesManager: recentProjectsStore,
    logger: settingsLogger,
  );
}
