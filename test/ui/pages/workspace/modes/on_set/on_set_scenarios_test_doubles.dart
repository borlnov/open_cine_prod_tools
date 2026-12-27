// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_picker.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_active_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../../../../on_set_photo_test_doubles.dart';
import '../../../../../referenced_image_test_doubles.dart';

/// The screenplay every scenario starts from: two sequences.
const onSetScenarioScreenplay =
    "INT. KITCHEN - DAY\n\nSAM enters.\n\nSAM\nHello.\n\nEXT. GARDEN - NIGHT\n\nAction two.\n";

/// The navigator of the scenarios' app, which the router pops a dialog off.
final onSetScenarioNavigatorKey = GlobalKey<NavigatorState>();

/// A router manager that records the pops it was asked for, and closes the dialog on top of the
/// scenarios' navigator when there is one, instead of navigating.
class OnSetScenarioRouterManager extends OcptRouterManager {
  /// The number of pops since the router was built.
  int popCount = 0;

  /// Whether a widget test has mounted the scenarios' app, so that its navigator can be asked.
  bool isNavigatorMounted = false;

  /// Count the pop, and pop the route on top of the navigator when it is not the home one.
  @override
  void pop<Y extends Object?>([Y? result]) {
    popCount++;
    final navigator = isNavigatorMounted ? onSetScenarioNavigatorKey.currentState : null;
    if (navigator != null && navigator.canPop()) {
      navigator.pop(result);
    }
  }
}

/// What the on-set mode handed to the export of the script supervisor's report.
class OnSetRecordedReportExport {
  /// The report built from what the mode holds.
  final OcptScriptReport report;

  /// The page setup the report was typeset with.
  final OcptPageSetup pageSetup;

  /// The project name the export was handed.
  final String projectName;

  /// Whether the report carries a title page.
  final bool includeTitlePage;

  /// Class constructor
  const OnSetRecordedReportExport({
    required this.report,
    required this.pageSetup,
    required this.projectName,
    required this.includeTitlePage,
  });
}

/// An export manager answering the report export with a saved file, and recording what it was
/// handed.
class OnSetRecordingExportManager extends OcptExportManager {
  /// Every report export run, in order.
  final List<OnSetRecordedReportExport> exports = [];

  /// Whether the next export throws instead of answering.
  bool shouldFail = false;

  /// Whether the next export answers as if the user had cancelled the dialog.
  bool shouldCancel = false;

  /// Class constructor
  OnSetRecordingExportManager() : super(fileSelectorManager: FileSelectorManager());

  /// Record the export, and answer as [shouldFail] and [shouldCancel] say.
  @override
  Future<OcptExportOutcome?> exportScriptReport({
    required OcptScriptReport report,
    required OcptPageSetup pageSetup,
    required OcptScriptReportLabels labels,
    required String projectName,
    required bool includeTitlePage,
    required String fileTypeLabel,
    Rect? shareAnchor,
  }) async {
    if (shouldFail) {
      throw StateError("The export was set to fail");
    }

    exports.add(
      OnSetRecordedReportExport(
        report: report,
        pageSetup: pageSetup,
        projectName: projectName,
        includeTitlePage: includeTitlePage,
      ),
    );

    return shouldCancel ? null : const OcptExportSaved("/tmp/report.pdf");
  }
}

/// In-memory preferences whose reads of the keys of the help of the modes can be held back, so that
/// a scenario can act on the mode between the moment the help asks whether to open and the moment
/// it is told.
base class OnSetGatedPreferences extends InMemorySharedPreferencesAsync {
  /// The gate the reads of the help's keys wait for, or null while they go through.
  Completer<void>? gate;

  /// Class constructor
  OnSetGatedPreferences() : super.empty();

  /// Read a boolean, once the gate is open for the keys of the help.
  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) async {
    await _waitFor(key);

    return super.getBool(key, options);
  }

  /// Read a string, once the gate is open for the keys of the help.
  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) async {
    await _waitFor(key);

    return super.getString(key, options);
  }

  /// Read a list of strings, once the gate is open for the keys of the help.
  @override
  Future<List<String>?> getStringList(String key, SharedPreferencesOptions options) async {
    await _waitFor(key);

    return super.getStringList(key, options);
  }

  /// Wait for the gate when [key] is one of the help of the modes.
  Future<void> _waitFor(String key) async {
    if (key.startsWith('MODE_HELP')) {
      await gate?.future;
    }
  }
}

/// The shared set-up of the on-set mode scenarios: the global managers, one temporary project per
/// scenario, the way a scenario mounts the mode and reads the database back.
class OnSetScenarioHarness {
  /// The in-memory store the preferences manager is backed by.
  final preferences = OnSetGatedPreferences();

  /// The preferences manager, backed by an in-memory store.
  late OcptPropertiesManager propertiesManager;

  /// The real projects manager.
  late OcptProjectsManager projectsManager;

  /// The locale the mounted app is shown in, or null for the default one.
  Locale? locale;

  /// The router the mode navigates through.
  final routerManager = OnSetScenarioRouterManager();

  /// The export manager the mode hands its documents to.
  final exportManager = OnSetRecordingExportManager();

  /// The folder holding the current scenario's project file.
  late Directory tempDir;

  /// The database of the open project.
  OcptProjectDatabase get database => projectsManager.currentProject!.database;

  /// The screenplay the project opened with: its first episode.
  String get screenplayId => projectsManager.currentProject!.primaryScreenplayId;

  /// Register the global managers once for the whole file.
  Future<void> setUpAll() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = preferences;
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
      ..registerSingleton<OcptRouterManager>(routerManager)
      ..registerSingleton<OcptExportManager>(exportManager);
  }

  /// Reset the preferences, then create a fresh project holding the scenario screenplay.
  Future<void> setUp() async {
    await propertiesManager.onSetTextSize.store(OcptOnSetTextSize.normal);
    await propertiesManager.onSetRole.store(OcptOnSetRole.scriptSupervisor);
    // The help opens by itself the first time a mode opens: a scenario that is not about it starts
    // with it off, so that no dialog stands over the mode it drives.
    await propertiesManager.modeHelpAutomatic.store(false);
    await propertiesManager.modeHelpSeenModes.delete();
    routerManager.popCount = 0;
    exportManager.exports.clear();
    exportManager.shouldFail = false;
    exportManager.shouldCancel = false;
    routerManager.isNavigatorMounted = false;
    preferences.gate = null;

    tempDir = await Directory.systemTemp.createTemp("ocpt_on_set_scenarios_");
    final result = await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    expect(result.status.isSuccess, isTrue);

    final project = projectsManager.currentProject!;
    await projectsManager.screenplayService
        .saveScreenplayText(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          fountainText: onSetScenarioScreenplay,
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
  }

  /// Close the project and remove its folder.
  Future<void> tearDown() async {
    await projectsManager.closeCurrentProject().okOrFail;
    await tempDir.delete(recursive: true);
  }

  /// Read the first episode's shots back from the database, in shot list order.
  Future<List<OcptShot>> readShots() async {
    final snapshot = await projectsManager.shotListService
        .loadShotList(database: database, screenplayId: screenplayId, episodeNumber: null)
        .valueOrFail;

    return [
      for (final sequence in snapshot.sequences.whereType<OcptSceneShotSequence>())
        ...sequence.shots,
    ];
  }

  /// Read the shot called [id] back from the database.
  Future<OcptShot> readShot(String id) async =>
      (await readShots()).firstWhere((shot) => shot.id == id);

  /// Read the shot being shot on each day back from the database.
  Future<Map<String, OcptActiveShot>> readActiveShots() =>
      projectsManager.onSetService.loadActiveShots(database: database).valueOrFail;

  /// Create [count] shots on the first scene straight in the database, returning their ids.
  Future<List<String>> seedShots(int count) async {
    final snapshot = await projectsManager.shotListService
        .loadShotList(database: database, screenplayId: screenplayId, episodeNumber: null)
        .valueOrFail;
    final sceneId = snapshot.sequences.whereType<OcptSceneShotSequence>().first.sceneId;
    final ids = <String>[];
    for (var index = 0; index < count; index++) {
      final id = await projectsManager.shotListService
          .createShot(database: database, screenplayId: screenplayId, sceneId: sceneId)
          .maybeValueOrFail;
      ids.add(id!);
    }

    return ids;
  }

  /// Give the set of the sequence of [shotId] a floor plan holding one camera of that shot.
  Future<void> seedFloorPlan(String shotId) async {
    final shot = await (database.select(
      database.ocptShotsTable,
    )..where((table) => table.id.equals(shotId))).getSingle();
    final setId = await projectsManager.locationsService
        .createSetLinkedToScene(database: database, sceneId: shot.sceneId!, name: 'KITCHEN')
        .valueOrFail;
    await projectsManager.floorPlanService
        .placeSymbol(
          database: database,
          setId: setId,
          sceneId: null,
          shotId: shotId,
          layer: OcptFloorPlanLayer.cameras,
          xM: 0,
          yM: 0,
        )
        .valueOrFail;
  }

  /// Add to [shotId] a storyboard panel whose image file is missing, or which holds no image at
  /// all unless [hasImage], with one arrow drawn over it when [isMarked], returning its id.
  Future<String> seedPanel(String shotId, {bool isMarked = false, bool hasImage = true}) async {
    final panelId = await projectsManager.storyboardService
        .addPanel(database: database, shotId: shotId)
        .valueOrFail;
    if (hasImage) {
      await testReferencePanelImage(
        database: database,
        panelId: panelId,
        path: '/missing/$panelId.png',
      );
    }
    if (isMarked) {
      await projectsManager.storyboardService
          .addAnnotation(
            database: database,
            panelId: panelId,
            kind: OcptStoryboardAnnotationKind.movementArrow,
            x1: 0.1,
            y1: 0.1,
            x2: 0.6,
            y2: 0.6,
          )
          .valueOrFail;
    }

    return panelId;
  }

  /// Make [shotId] the shot being shot on [dayId], straight in the database.
  Future<void> designate(String dayId, String shotId) => projectsManager.onSetService
      .setActiveShot(database: database, dayId: dayId, shotId: shotId)
      .okOrFail;

  /// Create the next take of [shotId] on [dayId] straight in the database, returning its id.
  Future<String> seedTake(String dayId, String shotId) => projectsManager.onSetService
      .createTake(database: database, shotId: shotId, shootingDayId: dayId)
      .valueOrFail;

  /// Read every live take back from the database, by shot then by number.
  Future<List<OcptTake>> readTakes() =>
      projectsManager.onSetService.loadTakes(database: database).valueOrFail;

  /// Create a shooting day on [date], returning its id.
  Future<String> seedDay(DateTime date) =>
      projectsManager.scheduleService.createDay(database: database, date: date).valueOrFail;

  /// Create a day on [date] holding [shotIds] in this order, returning the day id.
  Future<String> seedDayWithShots(DateTime date, List<String> shotIds) async {
    final dayId = await seedDay(date);
    final slotId =
        (await projectsManager.scheduleService.loadSchedule(database: database).valueOrFail)
            .slotsByDayId[dayId]!
            .first
            .id;
    for (final shotId in shotIds) {
      await projectsManager.scheduleService
          .placeShot(database: database, slotId: slotId, shotId: shotId)
          .maybeValueOrFail;
    }

    return dayId;
  }

  /// Wrap [child] with the localization delegates, the theme, a scaffold, and the workspace bloc a
  /// production mode expects its page to provide.
  Widget wrap(Widget child) => MaterialApp(
    navigatorKey: onSetScenarioNavigatorKey,
    locale: locale,
    theme: ocpt_theme.ocptTheme.lightThemeData,
    localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
    supportedLocales: Tr.delegate.supportedLocales,
    home: BlocProvider<OcptWorkspaceBloc>(
      create: (context) => OcptWorkspaceBloc(),
      child: Scaffold(body: child),
    ),
  );

  /// Size the test surface to [size] (a phone by default), mount the on-set mode with [metrics]
  /// (the touch ones by default) and settle.
  Future<void> mount(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    OcptOnSetMetrics metrics = OcptOnSetMetrics.touch,
    OcptOnSetPhotoPicker? photoPicker,
    OcptOwnedImageEncoder? photoEncoder,
    bool isMobile = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    routerManager.isNavigatorMounted = true;
    await tester.pumpWidget(
      wrap(
        OcptOnSetMode(
          metrics: metrics,
          photoPicker: photoPicker ?? FakeOnSetPhotoPicker(),
          photoEncoder: photoEncoder ?? FakeOwnedImageEncoder(),
          isMobile: isMobile,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Build the on-set mode as `mount` does, for a test that pumps it itself to watch it load.
  Widget modeForTest({Key? key, OcptOnSetMetrics metrics = OcptOnSetMetrics.touch}) =>
      OcptOnSetMode(
        key: key,
        metrics: metrics,
        photoPicker: FakeOnSetPhotoPicker(),
        photoEncoder: FakeOwnedImageEncoder(),
        isMobile: true,
      );

  /// Read the localizations of the mounted mode.
  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptOnSetMode)));

  /// Tap [target] and settle.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Let the real event loop run until [isDone] holds, then settle: a write goes through a real
  /// database, which a fake-async pump never waits for.
  Future<void> pumpUntil(WidgetTester tester, bool Function() isDone) async {
    for (var attempt = 0; attempt < 500; attempt++) {
      await tester.pump();
      if (isDone()) {
        break;
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    await tester.pumpAndSettle();
  }
}
