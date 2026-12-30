// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_save_location_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';

/// The navigator of the mounted mode, which the dialogs are popped through.
final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

/// A router manager that goes nowhere but closes the dialogs of the test's own navigator.
class ProductionRouterManager extends OcptRouterManager {
  /// Pop the route of the test's own navigator, when it can pop.
  @override
  void pop<Y extends Object?>([Y? result]) {
    final navigator = _navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop(result);
    }
  }
}

/// Wrap [child] as the workspace page does, at the text scale [textScale] and in [locale], a finger
/// having to travel [touchSlop] before it drags when a device says so.
Widget _wrap(Widget child, double textScale, Locale locale, double? touchSlop) => MaterialApp(
  navigatorKey: _navigatorKey,
  theme: ocpt_theme.ocptTheme.lightThemeData,
  locale: locale,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      gestureSettings: touchSlop == null ? null : DeviceGestureSettings(touchSlop: touchSlop),
    ),
    child: child!,
  ),
  home: BlocProvider<OcptWorkspaceBloc>(
    create: (context) => OcptWorkspaceBloc(),
    child: Scaffold(body: child),
  ),
);

/// The shared set-up of the production mode's tests: the global managers and one temporary project
/// per test.
class ProductionHarness {
  /// The preferences manager, backed by an in-memory store.
  late OcptPropertiesManager propertiesManager;

  /// The projects manager.
  late OcptProjectsManager projectsManager;

  /// The folder holding the current test's project file.
  late Directory tempDir;

  /// The stand-in of the native save dialog, null for the real one, which no test may reach.
  final OcptSaveLocationService? saveLocationService;

  /// The database of the open project.
  OcptProjectDatabase get database => projectsManager.currentProject!.database;

  /// Class constructor
  ProductionHarness({this.saveLocationService});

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
        OcptExportManager(
          fileSelectorManager: FileSelectorManager(),
          saveLocationService: saveLocationService,
        ),
      )
      ..registerSingleton<OcptRouterManager>(ProductionRouterManager());
  }

  /// Mount the production mode on a surface of [size], today being 12 April 2026.
  ///
  /// A test that mounts it ends on [leave]. [around] wraps the mode in what the workspace page
  /// provides above it, and the object [reveal] names is handed to the mode as the page hands the
  /// workspace's request, which is followed when [reveal] is null. Mounting again keeps the mode.
  Future<Tr> mount(
    WidgetTester tester, {
    Size size = const Size(1400, 900),
    double textScale = 1,
    Locale locale = const Locale("en", "GB"),
    Widget Function(Widget mode)? around,
    OcptObjectRevealRequest? reveal,
    double? touchSlop,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final mode = BlocBuilder<OcptWorkspaceBloc, OcptWorkspaceState>(
      builder: (context, workspace) => OcptProductionMode(
        now: () => DateTime(2026, 4, 12, 10),
        objectRevealRequest:
            reveal ??
            switch (workspace.revealRequest) {
              final OcptObjectRevealRequest request => request,
              _ => null,
            },
      ),
    );
    await tester.pumpWidget(_wrap(around?.call(mode) ?? mode, textScale, locale, touchSlop));
    await tester.pumpAndSettle();
    return Tr.of(tester.element(find.byType(OcptProductionMode)));
  }

  /// Take the mode down and let what it started finish, so that nothing still reads the project
  /// when it is closed.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    for (var turn = 0; turn < 10; turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pumpAndSettle();
    }
  }

  /// Put the preferences back to their defaults and create a fresh project.
  Future<void> setUp() async {
    await propertiesManager.modeHelpAutomatic.store(false);
    await propertiesManager.modeHelpSeenModes.delete();
    await propertiesManager.productionRightDockFraction.delete();
    await propertiesManager.productionLastRightDockTab.store(OcptProductionRightDockTab.inspector);
    await propertiesManager.productionLastView.store(OcptProductionView.timeline);
    await propertiesManager.productionDayWidth.delete();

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
