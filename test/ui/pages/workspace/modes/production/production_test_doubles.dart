// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:drift/drift.dart' show Value;
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';

/// A router manager that goes nowhere.
class ProductionRouterManager extends OcptRouterManager {
  /// Go nowhere.
  @override
  void pop<Y extends Object?>([Y? result]) {}
}

/// The shared set-up of the production mode's tests: the global managers and one temporary project
/// per test.
class ProductionHarness {
  /// The preferences manager, backed by an in-memory store.
  late OcptPropertiesManager propertiesManager;

  /// The projects manager.
  late OcptProjectsManager projectsManager;

  /// The folder holding the current test's project file.
  late Directory tempDir;

  /// The database of the open project.
  OcptProjectDatabase get database => projectsManager.currentProject!.database;

  /// Register the global managers once for the whole file.
  Future<void> setUpAll() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();

    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();

    OcptGlobalManager.instance.managers
      ..registerSingleton<OcptPropertiesManager>(propertiesManager)
      ..registerSingleton<OcptProjectsManager>(projectsManager)
      ..registerSingleton<OcptExportManager>(
        OcptExportManager(fileSelectorManager: FileSelectorManager()),
      )
      ..registerSingleton<OcptRouterManager>(ProductionRouterManager());
  }

  /// Put the preferences back to their defaults and create a fresh project.
  Future<void> setUp() async {
    await propertiesManager.productionRightDockFraction.delete();
    await propertiesManager.productionLastRightDockTab.store(OcptProductionRightDockTab.inspector);
    await propertiesManager.productionLastView.store(OcptProductionView.timeline);
    await propertiesManager.productionZoom.store(OcptProductionZoom.weeks);

    tempDir = await Directory.systemTemp.createTemp("ocpt_production_");
    final result = await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    if (!result.status.isSuccess) {
      throw StateError("The project could not be created");
    }
  }

  /// Close the project and remove its folder.
  Future<void> tearDown() async {
    await projectsManager.closeCurrentProject().okOrFail;
    await tempDir.delete(recursive: true);
  }

  /// Read the plan back from the database.
  Future<OcptProductionPlan> readPlan() =>
      projectsManager.productionService.loadPlan(database: database).valueOrFail;

  /// Create a person called [firstName] and return their id.
  Future<String> seedPerson(String firstName) async {
    final id = "person-$firstName";
    await database
        .into(database.ocptPeopleTable)
        .insert(OcptPeopleTableCompanion.insert(id: id, firstName: Value(firstName)));
    return id;
  }

  /// Create a task titled [title] from [start] to [deadline], and return its id.
  Future<String> seedTask(String title, DateTime start, DateTime deadline, {String? milestoneId}) =>
      projectsManager.productionService
          .createTask(
            database: database,
            title: title,
            startDate: start,
            deadline: deadline,
            milestoneId: milestoneId,
          )
          .valueOrFail;

  /// Create a milestone named [name] on [date], and return its id.
  Future<String> seedMilestone(String name, DateTime date) => projectsManager.productionService
      .createMilestone(database: database, name: name, date: date)
      .valueOrFail;
}
