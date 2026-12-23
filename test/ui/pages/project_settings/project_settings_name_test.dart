// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_view.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_file_section.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/widgets/ocpt_project_settings_name_section.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';

/// A router manager whose pop does nothing, the page being pumped without a router.
class _SilentRouterManager extends OcptRouterManager {
  /// Do nothing.
  @override
  void pop<Y extends Object?>([Y? result]) {}
}

/// A projects manager whose first rename fails, as a write the project file refused does.
class _FlakyProjectsManager extends OcptProjectsManager {
  /// Whether the next rename fails.
  bool failsNextRename = true;

  /// Class constructor
  _FlakyProjectsManager({required super.propertiesManager}) : super(appLanguageCode: () => 'en');

  /// Fail once when told to, then rename as usual.
  @override
  Future<OcptDatabaseOutcome> renameCurrentProject(String name) async {
    if (failsNextRename) {
      failsNextRename = false;

      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.databaseError);
    }

    return super.renameCurrentProject(name);
  }
}

/// Wraps [child] with the localization delegates so [Tr.of] lookups resolve in tests.
Widget _wrap(Widget child) => MaterialApp(
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: child,
);

/// Run the tests of the project name card of the project settings page.
void main() {
  late OcptPropertiesManager propertiesManager;
  late Directory tempDir;
  late OcptProjectsManager projectsManager;

  /// Write the name a teammate's device gave the project, as the sync applies it, and read it into
  /// the open project unless [isRead] is false.
  Future<void> teammateRenames(String name, {bool isRead = true}) async {
    final database = projectsManager.currentProject!.fileDatabase;
    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: 'teammate');
      final current = await database.select(database.ocptProjectNamesTable).getSingleOrNull();
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptProjectNamesTable,
        rowId: OcptProjectNameService.rowId(),
        current: current,
        next:
            current?.copyWith(name: name) ??
            OcptProjectNameRow(id: OcptProjectNameService.rowId(), name: name, isDeleted: false),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
    if (isRead) {
      await projectsManager.refreshCurrentProjectName().okOrFail;
    }
  }

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    tempDir = await Directory.systemTemp.createTemp('ocpt_project_settings_name_test_');
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => 'en',
    );
    await projectsManager.initLifeCycle();
    await projectsManager.createProject(
      name: 'My Movie',
      filePath: p.join(tempDir.path, 'movie.ocpt'),
    );

    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    managers.registerSingleton<OcptRouterManager>(_SilentRouterManager());
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Pump the settings page over a fresh bloc, and answer the bloc.
  Future<OcptProjectSettingsBloc> pumpView(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1950));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final bloc = OcptProjectSettingsBloc(projectsManager: projectsManager);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrap(
        BlocProvider<OcptProjectSettingsBloc>.value(
          value: bloc,
          child: const OcptProjectSettingsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    return bloc;
  }

  /// A finder for the field of the name card.
  Finder nameField() => find.descendant(
    of: find.byType(OcptProjectSettingsNameSection),
    matching: find.byType(TextField),
  );

  testWidgets('is the first card of the page, showing the name the project goes by', (
    tester,
  ) async {
    await pumpView(tester);

    final context = tester.element(find.byType(OcptProjectSettingsView));
    expect(find.text(Tr.of(context).projectSettingsNameSectionTitle), findsOneWidget);
    expect(tester.widget<TextField>(nameField()).controller!.text, 'My Movie');
    expect(
      tester.getTopLeft(find.byType(OcptProjectSettingsNameSection)).dy,
      lessThan(tester.getTopLeft(find.byType(OcptProjectSettingsFileSection)).dy),
    );
  });

  testWidgets('submitting a name renames the project and marks the page changed', (tester) async {
    final bloc = await pumpView(tester);

    await tester.enterText(nameField(), '  Les Vagues ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(projectsManager.currentProject!.name, 'Les Vagues');
    expect(bloc.state.projectName, 'Les Vagues');
    expect(bloc.state.hasChanged, isTrue);
    expect(tester.widget<TextField>(nameField()).controller!.text, 'Les Vagues');
  });

  testWidgets('losing the focus commits the name too', (tester) async {
    final bloc = await pumpView(tester);

    await tester.tap(nameField());
    await tester.enterText(nameField(), 'Les Vagues');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(projectsManager.currentProject!.name, 'Les Vagues');
    expect(bloc.state.hasChanged, isTrue);
  });

  testWidgets('a blank field goes back to the current name and writes nothing', (tester) async {
    final bloc = await pumpView(tester);

    await tester.enterText(nameField(), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(nameField()).controller!.text, 'My Movie');
    expect(projectsManager.currentProject!.name, 'My Movie');
    expect(bloc.state.hasChanged, isFalse);
  });

  testWidgets('the name already standing is not written again', (tester) async {
    final bloc = await pumpView(tester);

    await tester.enterText(nameField(), ' My Movie ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.hasChanged, isFalse);
    expect(tester.widget<TextField>(nameField()).controller!.text, 'My Movie');
  });

  testWidgets('shows a rename received while the page is open', (tester) async {
    final bloc = await pumpView(tester);

    await teammateRenames('Les Vagues');
    await tester.pumpAndSettle();

    expect(bloc.state.projectName, 'Les Vagues');
    expect(bloc.state.hasChanged, isFalse);
    expect(tester.widget<TextField>(nameField()).controller!.text, 'Les Vagues');
  });

  testWidgets('a focused field nobody typed in takes a received rename, and keeps it on blur', (
    tester,
  ) async {
    final bloc = await pumpView(tester);
    await tester.tap(nameField());
    await tester.pump();

    await teammateRenames('Les Vagues');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(nameField()).controller!.text, 'Les Vagues');

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(projectsManager.currentProject!.name, 'Les Vagues');
    expect(bloc.state.hasChanged, isFalse);
  });

  testWidgets('what is being typed is kept when a rename is received', (tester) async {
    await pumpView(tester);
    await tester.enterText(nameField(), 'Mine');

    await teammateRenames('Les Vagues');
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(nameField()).controller!.text, 'Mine');
  });

  testWidgets('the name a teammate wrote and the page never saw is told when replaced', (
    tester,
  ) async {
    final bloc = await pumpView(tester);
    await projectsManager.renameCurrentProject('Les Vagues').okOrFail;
    await tester.pumpAndSettle();
    await teammateRenames('Les Ondes', isRead: false);

    await tester.enterText(nameField(), 'Mine');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final database = projectsManager.currentProject!.fileDatabase;
    final conflicts = await (database.select(
      database.ocptSyncConflictsTable,
    )..where((conflict) => conflict.targetTableName.equals('project_names'))).get();
    expect(conflicts.single.loserText, contains('Les Ondes'));
    expect(bloc.state.projectName, 'Mine');
  });

  testWidgets('the name the page shows is the one the project has, not the typed text', (
    tester,
  ) async {
    final bloc = await pumpView(tester);

    await tester.enterText(nameField(), '  Les Vagues  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(bloc.state.projectName, projectsManager.currentProject!.name);
  });

  group('a write the project refuses', () {
    setUp(() async {
      await projectsManager.disposeLifeCycle();
      projectsManager = _FlakyProjectsManager(propertiesManager: propertiesManager);
      await projectsManager.initLifeCycle();
      await projectsManager.createProject(
        name: 'My Movie',
        filePath: p.join(tempDir.path, 'flaky.ocpt'),
      );
    });

    testWidgets('a failed write puts the standing name back, and the same name can be submitted', (
      tester,
    ) async {
      final bloc = await pumpView(tester);

      await tester.enterText(nameField(), 'Les Vagues');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(nameField()).controller!.text, 'My Movie');
      expect(projectsManager.currentProject!.name, 'My Movie');

      await tester.enterText(nameField(), 'Les Vagues');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(projectsManager.currentProject!.name, 'Les Vagues');
      expect(bloc.state.projectName, 'Les Vagues');
    });
  });

  testWidgets('leaving the page while typing keeps the typed name', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // The page owns its bloc, as the app's own route does: the bloc is closed with the page.
    await tester.pumpWidget(
      _wrap(
        BlocProvider<OcptProjectSettingsBloc>(
          create: (_) => OcptProjectSettingsBloc(projectsManager: projectsManager),
          child: const OcptProjectSettingsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(nameField(), 'Les Vagues');
    // The page goes away with the field still holding the focus and the text uncommitted.
    await tester.pumpWidget(_wrap(const SizedBox()));
    await tester.pumpAndSettle();

    expect(projectsManager.currentProject!.name, 'Les Vagues');
  });
}
