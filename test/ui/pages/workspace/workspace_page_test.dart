// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_spell_check_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_page.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_source_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_switcher.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_status_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_page.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:super_editor/super_editor.dart';

import '../../../ocpt_result_expectations.dart';

/// A router manager whose [pop] records that it was called and closes a dialog or a sheet over the
/// page: these page tests pump the workspace page directly, without a real GoRouter for it to
/// operate on.
class _RecordingRouterManager extends OcptRouterManager {
  /// The navigator of the app under test.
  final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();

  /// Whether [pop] was called with nothing over the page, hence to leave it.
  bool popped = false;

  /// Close what is over the page, or record that the page was left.
  @override
  void pop<Y extends Object?>([Y? result]) {
    final state = navigator.currentState!;
    if (state.canPop()) {
      state.pop(result);
    } else {
      popped = true;
    }
  }
}

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve, and
/// [ocpt_theme.ocptTheme]'s light theme so widgets reading its `OcptSpecificColors` extension
/// resolve one, just like the real app always does.
Widget _wrapWithLocalization(Widget child) => MaterialApp(
  navigatorKey:
      (OcptGlobalManager.instance.managers.get<OcptRouterManager>() as _RecordingRouterManager)
          .navigator,
  theme: ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: child,
);

/// The miniature hunspell pair this file's spell-check manager stands the two ~1 MB bundled
/// dictionaries up with — the screenplay mode's `OcptEditorBloc` resolves that manager and asks it
/// to load the open project's language, and parsing a real dictionary in an isolate would cost far
/// more than anything this file actually asserts on.
Future<String> _loadMiniatureDictionaryAsset(String assetKey) async =>
    assetKey.endsWith(".aff") ? "SET UTF-8\n" : "2\nthe\nscene\n";

/// Run the tests of [OcptWorkspacePage].
void main() {
  // A blinking caret schedules a repeating `Timer`/`Ticker` for as long as the styled editor has
  // a selection, which never lets `pumpAndSettle` settle; this file never gives the styled editor
  // a selection, but the raw source field's own `TextField` shares the same concern.
  BlinkController.indeterminateAnimationsEnabled = false;

  // OcptWorkspacePage builds its OcptWorkspaceBloc (and, in screenplay mode, OcptEditorPage's own
  // OcptEditorBloc) internally, both resolving their managers from globalGetIt() by default; real
  // (but test-controlled) instances are registered in the app's actual GetIt instance once, like
  // the editor page test does.
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late _RecordingRouterManager routerManager;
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

    routerManager = _RecordingRouterManager();

    OcptGlobalManager.instance.managers
      ..registerSingleton<OcptPropertiesManager>(propertiesManager)
      ..registerSingleton<OcptProjectsManager>(projectsManager)
      ..registerSingleton<OcptRouterManager>(routerManager)
      ..registerSingleton<OcptExportManager>(
        OcptExportManager(fileSelectorManager: FileSelectorManager()),
      )
      ..registerSingleton<OcptSpellCheckManager>(
        OcptSpellCheckManager(loadAsset: _loadMiniatureDictionaryAsset),
      );
  });

  tearDownAll(
    () => OcptGlobalManager.instance.managers.get<OcptSpellCheckManager>().disposeLifeCycle(),
  );

  setUp(() async {
    await propertiesManager.deleteAll();
    // The help opens by itself the first time a mode opens: a scenario that is not about it starts
    // with it off.
    await propertiesManager.modeHelpAutomatic.store(false);
    // Most of the tests below exercise the raw mode's own `TextField`, and disable page
    // simulation so the source field takes the full centre width regardless of the window size
    // `flutter_test` gives this suite.
    await propertiesManager.editorMode.store(OcptEditorMode.raw);
    await propertiesManager.isPageSimulationEnabled.store(false);
    routerManager.popped = false;

    tempDir = await Directory.systemTemp.createTemp("ocpt_workspace_page_test_");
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

  testWidgets('defaults to the screenplay mode, with the mode switcher always shown', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapWithLocalization(const OcptWorkspacePage()));
    await tester.pumpAndSettle();

    expect(find.byType(OcptEditorPage), findsOneWidget);
    expect(find.byType(OcptWorkspaceModeSwitcher), findsOneWidget);
  });

  testWidgets('switching to Budget shows the budget mode; switching back shows the editor', (
    tester,
  ) async {
    // Wide enough that the budget mode's own header shows every one of its controls without
    // overflowing — `flutter_test`'s own substituted test font renders its short labels far
    // wider than any real font does.
    tester.view.physicalSize = const Size(1750, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapWithLocalization(const OcptWorkspacePage()));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptWorkspacePage)));

    await tester.tap(find.text(tr.workspaceModeBudget));
    await tester.pumpAndSettle();

    expect(find.byType(OcptEditorPage), findsNothing);
    expect(find.byType(OcptBudgetMode), findsOneWidget);
    expect(find.byType(OcptEditorSourceField), findsNothing);

    await tester.tap(find.text(tr.workspaceModeScreenplay));
    await tester.pumpAndSettle();

    expect(find.byType(OcptEditorPage), findsOneWidget);
    expect(find.byType(OcptBudgetMode), findsNothing);
  });

  testWidgets('an edit survives a round trip through another mode', (tester) async {
    const editedText = "INT. HOUSE - DAY\n\nAction.\n";

    // Wide enough that the budget mode's own header — this test passes through it too — never
    // overflows under `flutter_test`'s own substituted test font; see the Budget test above.
    tester.view.physicalSize = const Size(1750, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapWithLocalization(const OcptWorkspacePage()));
    await tester.pumpAndSettle();

    final tr = Tr.of(tester.element(find.byType(OcptWorkspacePage)));

    final textFieldFinder = find.descendant(
      of: find.byType(OcptEditorSourceField),
      matching: find.byType(TextField),
    );
    await tester.enterText(textFieldFinder, editedText);
    // Well short of the real 2 s autosave debounce: leaving the screenplay mode right after must
    // still flush the edit on its own, not rely on the debounce having fired already.
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text(tr.workspaceModeBudget));
    await tester.pumpAndSettle();

    await tester.tap(find.text(tr.workspaceModeScreenplay));
    await tester.pumpAndSettle();

    final project = projectsManager.currentProject!;
    final storedText = await projectsManager.screenplayService
        .loadScreenplayText(database: project.database, screenplayId: project.primaryScreenplayId)
        .valueOrFail;
    expect(storedText, editedText);
    // The project itself must have stayed open across the mode switch: only the workspace's own
    // back action closes it.
    expect(routerManager.popped, isFalse);
  });

  testWidgets('switching episode remounts the mode', (tester) async {
    final project = projectsManager.currentProject!;
    final firstEpisodeId = project.primaryScreenplayId;
    final secondEpisodeId = await projectsManager.screenplayService
        .createEpisode(database: project.database, title: "Episode two")
        .maybeValueOrFail;
    expect(secondEpisodeId, isNotNull);

    await tester.pumpWidget(_wrapWithLocalization(const OcptWorkspacePage()));
    await tester.pumpAndSettle();

    // The keyed remount (`OcptWorkspacePage._buildActiveMode`) is what this test is actually about:
    // a fresh key means a fresh `OcptEditorPage` element, and therefore a fresh `OcptEditorBloc`
    // loading from scratch, rather than the very same widget instance simply being rebuilt in
    // place.
    expect(
      tester.widget<OcptEditorPage>(find.byType(OcptEditorPage)).key,
      ValueKey<String?>(firstEpisodeId),
    );

    final tr = Tr.of(tester.element(find.byType(OcptWorkspacePage)));
    await tester.tap(find.byTooltip(tr.workspaceEpisodeSelectorTooltip));
    await tester.pumpAndSettle();

    await tester.tap(find.text(tr.workspaceEpisodeTitledLabel(2, "Episode two")));
    await tester.pumpAndSettle();

    expect(
      tester.widget<OcptEditorPage>(find.byType(OcptEditorPage)).key,
      ValueKey<String?>(secondEpisodeId),
    );
  });

  for (final (width, hidesBars) in [(390.0, true), (700.0, false)]) {
    testWidgets("at $width px the keyboard ${hidesBars ? "takes" : "leaves"} the two bars", (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(_wrapWithLocalization(const OcptWorkspacePage()));
      await tester.pumpAndSettle();
      final tr = Tr.of(tester.element(find.byType(OcptWorkspacePage)));
      // A phone's bar keeps the resources behind `More`.
      if (width <= 600) {
        await tester.tap(find.byTooltip(tr.workspaceModeMore));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip(tr.workspaceModeResources));
      await tester.pumpAndSettle();
      // A wider window starts with the list shut, a phone opens on it.
      if (width > 600) {
        await tester.tap(find.byTooltip(tr.workspaceToggleLeftDockTooltip));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip(tr.resourcesToggleSearchTooltip));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, "Martin");
      await tester.pumpAndSettle();

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final bars = hidesBars ? findsNothing : findsOneWidget;
      expect(find.byType(OcptWorkspaceModeSwitcher), bars);
      expect(find.byType(OcptWorkspaceStatusBar), bars);
      final editable = tester.state<EditableTextState>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      expect(editable.widget.focusNode.hasFocus, isTrue);
      expect(find.text("Martin"), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      expect(find.byType(OcptWorkspaceModeSwitcher), findsOneWidget);
      expect(find.byType(OcptWorkspaceStatusBar), findsOneWidget);
    });
  }

  testWidgets('at 390 px the chosen mode order shows in the bar and is kept', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapWithLocalization(const OcptWorkspacePage()));
    await tester.pumpAndSettle();
    final tr = Tr.of(tester.element(find.byType(OcptWorkspacePage)));
    final firstEntry = find
        .descendant(of: find.byType(OcptWorkspaceModeSwitcher), matching: find.byType(Text))
        .first;

    await tester.tap(find.byTooltip(tr.workspaceModeMore));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.workspaceModeChooseOrderAction));
    await tester.pumpAndSettle();
    // The last row is the budget, the second one the head of the bar, under its heading.
    tester.widget<ReorderableListView>(find.byType(ReorderableListView)).onReorderItem!(9, 1);
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.workspaceModeOrderDoneAction));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(firstEntry).data, tr.workspaceModeBudget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_wrapWithLocalization(const OcptWorkspacePage()));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(firstEntry).data, tr.workspaceModeBudget);
    expect(tester.takeException(), isNull);
  });
}
