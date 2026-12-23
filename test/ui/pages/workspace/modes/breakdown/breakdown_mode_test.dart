// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_xlsx_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_sheets_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';

/// The navigator [_wrapWithLocalization] mounts, so [_RecordingRouterManager.pop] can close a
/// dialog opened through `showDialog` (the export panel, the breakdown sheets options dialog)
/// exactly as the real `GoRouter.pop` would — both push onto the very same root `Navigator`. See
/// `test/ui/pages/editor/editor_page_test_doubles.dart`'s own instance of the same pattern.
final _navigatorKey = GlobalKey<NavigatorState>();

/// A router manager whose [pop] pops [_navigatorKey]'s own navigator, so a dialog opened through
/// `showDialog` genuinely closes: this mode's own bloc resolves its router manager from
/// `globalGetIt()`, with no real GoRouter for `pop` to delegate to.
class _RecordingRouterManager extends OcptRouterManager {
  /// Pop the route of the test's own navigator, when it can pop.
  @override
  void pop<Y extends Object?>([Y? result]) {
    final navigator = _navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop(result);
    }
  }
}

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve in tests,
/// [_navigatorKey] so [_RecordingRouterManager.pop] can close a dialog opened through
/// `showDialog`, [ocpt_theme.ocptTheme]'s light theme so widgets reading its `OcptSpecificColors`
/// extension (the script view's own backdrop) resolve one, a bare [Scaffold]: unlike
/// `OcptEditorPage`, a production mode expects the real `OcptWorkspacePage` to provide one, and an
/// `OcptWorkspaceBloc` ancestor — `OcptWorkspacePage` always provides one too, and this mode now
/// reads it for the toolbar episode selector's episodes/selection.
Widget _wrapWithLocalization(Widget child) => MaterialApp(
  navigatorKey: _navigatorKey,
  theme: ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: BlocProvider<OcptWorkspaceBloc>(
    create: (context) => OcptWorkspaceBloc(),
    child: Scaffold(body: child),
  ),
);

/// An export manager whose [exportBreakdownXlsx] is stubbed and records the episode tag it was
/// handed, so a test can tell what `OcptBreakdownMode` itself computed and dispatched — the mode's
/// own `_episodeExportTag`, not the bloc's own scoped episode, is under test here.
class _RecordingExportManager extends OcptExportManager {
  /// The episode tag of the last [exportBreakdownXlsx] call.
  String? lastExportedEpisodeTag;

  /// Class constructor
  _RecordingExportManager() : super(fileSelectorManager: const FileSelectorManager());

  /// Remember the episode tag, and answer that the workbook was saved under the project name.
  @override
  Future<OcptExportOutcome?> exportBreakdownXlsx({
    required FountainDocument document,
    required OcptBreakdownSnapshot snapshot,
    required OcptPageSetup pageSetup,
    required OcptBreakdownXlsxLabels labels,
    required String projectName,
    required String fileTypeLabel,
    String? episodeTag,
    Rect? shareAnchor,
  }) async {
    lastExportedEpisodeTag = episodeTag;
    return OcptExportSaved("/tmp/$projectName.xlsx");
  }
}

/// Run the tests of [OcptBreakdownMode].
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;

  setUpAll(() async {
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
      ..registerSingleton<OcptRouterManager>(_RecordingRouterManager())
      ..registerSingleton<OcptExportManager>(
        OcptExportManager(fileSelectorManager: const FileSelectorManager()),
      );
  });

  setUp(() async {
    // The help opens by itself the first time a mode opens: these scenarios start with it off.
    await propertiesManager.modeHelpAutomatic.store(false);
    tempDir = await Directory.systemTemp.createTemp("ocpt_breakdown_mode_test_");
    final result = await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    expect(result.status.isSuccess, isTrue);
  });

  tearDown(() async {
    await projectsManager.closeCurrentProject().okOrFail;
    await tempDir.delete(recursive: true);
  });

  /// A finder scoped to the export panel's own `AlertDialog`, so its card title (`Breakdown
  /// sheets`) can't collide with anything else on screen.
  Finder inPanel(Finder matching) =>
      find.descendant(of: find.byType(AlertDialog), matching: matching);

  /// Swaps the registered `OcptExportManager` for [manager] for the rest of the current test,
  /// restoring the shared real one afterward — `OcptBreakdownBloc` resolves its export manager from
  /// `globalGetIt()` (it's built by the mode itself, with no test seam of its own), so this is what
  /// lets a test observe what a real export call was handed.
  void useExportManager(OcptExportManager manager) {
    final managers = OcptGlobalManager.instance.managers;
    final previous = managers.get<OcptExportManager>();
    managers
      // `unregister` returns `FutureOr` only because it may await a disposing function; none is
      // registered here, so it never actually returns anything to wait for.
      // ignore: discarded_futures
      ..unregister<OcptExportManager>()
      ..registerSingleton<OcptExportManager>(manager);
    addTearDown(() {
      managers
        // See the identical `unregister` call above for why this is safe to leave un-awaited.
        // ignore: discarded_futures
        ..unregister<OcptExportManager>()
        ..registerSingleton<OcptExportManager>(previous);
    });
  }

  testWidgets("with no scene at all, the export panel's own card is unavailable and says why", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapWithLocalization(const OcptBreakdownMode()));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptBreakdownMode)));

    await tester.tap(find.byTooltip(tr.workspaceExportTooltip));
    await tester.pumpAndSettle();

    expect(find.text(tr.breakdownExportPanelTitle), findsOneWidget);
    expect(inPanel(find.text(tr.breakdownExportSheetsTitle)), findsOneWidget);
    expect(inPanel(find.text(tr.breakdownExportXlsxTitle)), findsOneWidget);
    // Both cards share the same reason: neither has a scene to print or write a row for.
    expect(inPanel(find.text(tr.breakdownExportUnavailableReason)), findsNWidgets(2));
    expect(inPanel(find.text(tr.breakdownExportSheetsDescription)), findsNothing);
    expect(inPanel(find.text(tr.breakdownExportXlsxDescription)), findsNothing);

    // Unavailable: tapping it pops nothing, so the panel stays open.
    await tester.tap(inPanel(find.text(tr.breakdownExportSheetsTitle)));
    await tester.pumpAndSettle();
    expect(find.text(tr.breakdownExportPanelTitle), findsOneWidget);
  });

  testWidgets(
    "once the screenplay holds a scene, picking the card opens its own export options dialog",
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final project = projectsManager.currentProject!;
      await projectsManager.screenplayService
          .saveScreenplayText(
            database: project.database,
            screenplayId: project.primaryScreenplayId,
            fountainText: "INT. KITCHEN - DAY\n\nAction.\n",
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;

      await tester.pumpWidget(_wrapWithLocalization(const OcptBreakdownMode()));
      await tester.pumpAndSettle();

      final tr = Tr.of(tester.element(find.byType(OcptBreakdownMode)));

      await tester.tap(find.byTooltip(tr.workspaceExportTooltip));
      await tester.pumpAndSettle();

      expect(inPanel(find.text(tr.breakdownExportUnavailableReason)), findsNothing);
      expect(inPanel(find.text(tr.breakdownExportSheetsDescription)), findsOneWidget);
      expect(inPanel(find.text(tr.breakdownExportXlsxDescription)), findsOneWidget);

      await tester.tap(inPanel(find.text(tr.breakdownExportSheetsTitle)));
      await tester.pumpAndSettle();

      expect(find.text(tr.breakdownExportPanelTitle), findsNothing);
      expect(find.byType(OcptBreakdownSheetsExportDialog), findsOneWidget);
    },
  );

  testWidgets(
    "picking the workbook card dispatches the export request directly, with no options dialog "
    "of its own",
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final project = projectsManager.currentProject!;
      await projectsManager.screenplayService
          .saveScreenplayText(
            database: project.database,
            screenplayId: project.primaryScreenplayId,
            fountainText: "INT. KITCHEN - DAY\n\nAction.\n",
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;

      await tester.pumpWidget(_wrapWithLocalization(const OcptBreakdownMode()));
      await tester.pumpAndSettle();

      final tr = Tr.of(tester.element(find.byType(OcptBreakdownMode)));

      await tester.tap(find.byTooltip(tr.workspaceExportTooltip));
      await tester.pumpAndSettle();

      await tester.tap(inPanel(find.text(tr.breakdownExportXlsxTitle)));
      await tester.pumpAndSettle();

      expect(find.text(tr.breakdownExportPanelTitle), findsNothing);
      expect(find.byType(OcptBreakdownSheetsExportDialog), findsNothing);
      expect(find.byType(OcptBreakdownMode), findsOneWidget);
    },
  );

  testWidgets(
    "a project holding one episode dispatches a null episode tag when exporting the workbook",
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final project = projectsManager.currentProject!;
      await projectsManager.screenplayService
          .saveScreenplayText(
            database: project.database,
            screenplayId: project.primaryScreenplayId,
            fountainText: "INT. KITCHEN - DAY\n\nAction.\n",
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;

      final exportManager = _RecordingExportManager();
      useExportManager(exportManager);

      await tester.pumpWidget(_wrapWithLocalization(const OcptBreakdownMode()));
      await tester.pumpAndSettle();

      final tr = Tr.of(tester.element(find.byType(OcptBreakdownMode)));

      await tester.tap(find.byTooltip(tr.workspaceExportTooltip));
      await tester.pumpAndSettle();

      await tester.tap(inPanel(find.text(tr.breakdownExportXlsxTitle)));
      await tester.pumpAndSettle();

      expect(exportManager.lastExportedEpisodeTag, isNull);
    },
  );

  testWidgets("a project holding two episodes dispatches the selected one's tag when exporting the "
      "workbook", (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final project = projectsManager.currentProject!;
    await projectsManager.screenplayService
        .saveScreenplayText(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          fountainText: "INT. KITCHEN - DAY\n\nAction.\n",
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
    final secondEpisodeId = await projectsManager.screenplayService
        .createEpisode(database: project.database)
        .maybeValueOrFail;

    final exportManager = _RecordingExportManager();
    useExportManager(exportManager);

    await tester.pumpWidget(_wrapWithLocalization(const OcptBreakdownMode()));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(OcptBreakdownMode));
    final tr = Tr.of(context);

    // The workspace bloc lands on the first episode by default; select the second one so the
    // exported tag can be told apart from what a single-episode project would produce.
    context.read<OcptWorkspaceBloc>().add(
      OcptWorkspaceEpisodeSelectedEvent(episodeId: secondEpisodeId!),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(tr.workspaceExportTooltip));
    await tester.pumpAndSettle();

    await tester.tap(inPanel(find.text(tr.breakdownExportXlsxTitle)));
    await tester.pumpAndSettle();

    expect(exportManager.lastExportedEpisodeTag, tr.workspaceEpisodeTag(2));
  });

  testWidgets(
    "the compact banner shows an orphaned role and tapping it asks to reveal it in Resources",
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final project = projectsManager.currentProject!;
      await projectsManager.screenplayService
          .saveScreenplayText(
            database: project.database,
            screenplayId: project.primaryScreenplayId,
            fountainText: "INT. HOUSE - DAY\n\nCLARA\nHello.\n",
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;

      await tester.pumpWidget(_wrapWithLocalization(const OcptBreakdownMode()));
      await tester.pumpAndSettle();

      // No trouble yet: the banner is absent.
      final tr = Tr.of(tester.element(find.byType(OcptBreakdownMode)));
      expect(find.text(tr.roleAlertCompactOrphanedLine("CLARA")), findsNothing);

      // Orphan CLARA, then force the mode to reload — the compact banner is a pure read over roles
      // already loaded, so a fresh load is all a test needs to see it change. The bloc lives below
      // `OcptWorkspaceShell` (`OcptBreakdownMode` itself only wires the `BlocProvider` up), so
      // that's where a test reaches it from — mirroring
      // `editor_page_mode_switch_and_menus_test.dart`'s own `BlocProvider.of` calls.
      await projectsManager.screenplayService
          .saveScreenplayText(
            database: project.database,
            screenplayId: project.primaryScreenplayId,
            fountainText: "INT. HOUSE - DAY\n\nAction, no dialogue anymore.\n",
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;
      final shellContext = tester.element(find.byType(OcptWorkspaceShell));
      BlocProvider.of<OcptBreakdownBloc>(shellContext).add(const AsyncInitEvent());
      await tester.pumpAndSettle();

      expect(find.text(tr.roleAlertCompactOrphanedLine("CLARA")), findsOneWidget);

      await tester.tap(find.text(tr.roleAlertCompactOrphanedLine("CLARA")));
      await tester.pumpAndSettle();

      // Having no role sheet of its own, the breakdown mode asks the workspace to reveal the
      // role in the resources mode instead, on its roles tab.
      final workspaceState = BlocProvider.of<OcptWorkspaceBloc>(shellContext).state;
      expect(workspaceState.mode, OcptWorkspaceMode.resources);
      expect(
        workspaceState.revealRequest,
        isA<OcptResourcesRevealRequest>().having(
          (request) => request.tab,
          "tab",
          OcptResourcesTab.roles,
        ),
      );
    },
  );
}
