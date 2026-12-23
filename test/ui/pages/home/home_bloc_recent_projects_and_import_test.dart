// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_relay_host_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_imported_fountain_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_host_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_sharing.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_import_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_event.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_recent_project_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../../ocpt_result_expectations.dart';
import 'home_bloc_test_doubles.dart';

/// A projects manager that closes the database of every project it creates, so the first write
/// into that project fails.
class _ClosedAfterCreateProjectsManager extends TestProjectsManager {
  /// Class constructor
  _ClosedAfterCreateProjectsManager({
    required super.directory,
    super.propertiesManager,
    super.appLanguageCode,
  });

  /// Create the project as the real manager does, then close its database.
  @override
  Future<ResultWithStatus<OcptProjectStatus, OcptOpenProjectModel>> createProject({
    required String name,
    required String filePath,
  }) async {
    final result = await super.createProject(name: name, filePath: filePath);
    await result.value?.database.close();

    return result;
  }
}

/// Run the tests of the home bloc recent projects and import.
void main() {
  late OcptPropertiesManager propertiesManager;

  late OcptProjectsManager projectsManager;

  late Directory tempDir;

  setUpAll(() async {
    // Creating the global manager makes appLogger() (used by the bloc's own error paths)
    // resolvable; the bloc's dependencies themselves are passed to it explicitly below.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    tempDir = await Directory.systemTemp.createTemp("ocpt_home_bloc_test_");
    projectsManager = TestProjectsManager(
      directory: tempDir,
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Builds a bloc wired to the test project manager, defaulting every dialog-facing dependency
  /// to a fake that cancels (returns null), so a test not exercising the import flow never
  /// touches a real file dialog.
  OcptHomeBloc buildBloc({
    OcptExportManager? exportManager,
    FileSelectorManager? fileSelectorManager,
    OcptRouterManager? routerManager,
    OcptRelayHostManager? relayHostManager,
  }) => OcptHomeBloc(
    propertiesManager: propertiesManager,
    projectsManager: projectsManager,
    routerManager: routerManager ?? RecordingRouterManager(),
    fileSelectorManager: fileSelectorManager ?? const FileSelectorManager(),
    exportManager: exportManager ?? FakeExportManager(),
    syncManager: OcptSyncManager(
      projectsManager: projectsManager,
      propertiesManager: propertiesManager,
    ),
    relayHostManager: relayHostManager ?? FakeRelayHostManager(),
  );

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<OcptHomeState> waitForState(
    OcptHomeBloc bloc,
    bool Function(OcptHomeState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  test("refreshes the recent projects list once the workspace pops back", () async {
    final filePath = p.join(tempDir.path, "Series.ocpt");
    final routerManager = RecordingRouterManager(
      whilePushed: () async {
        // What a session in the workspace does: the settings page's Episodes card adds one, and
        // closing the project is what writes the new count onto the recent projects entry.
        final project = projectsManager.currentProject!;
        expect(
          await projectsManager.screenplayService
              .createEpisode(database: project.database)
              .maybeValueOrFail,
          isNotNull,
        );
        await projectsManager.closeCurrentProject().okOrFail;
      },
    );

    final bloc = buildBloc(routerManager: routerManager);

    bloc.add(const OcptHomeCreateProjectRequestedEvent(name: "Series", fileTypeLabel: "Project"));
    final state = await waitForState(
      bloc,
      (state) =>
          state.recentProjects.length == 1 && state.recentProjects.single.project.episodeCount == 2,
    );

    expect(
      state.recentProjects.single.project.path,
      filePath,
      reason:
          "the card the user comes back to must carry the count the project ended with, not "
          "the one it was created with",
    );

    await bloc.close();
  });

  test("shows a project added to the list from outside its own navigation", () async {
    // Joining a shared project is the case: the join opens the freshly written project — which adds
    // it to the recent list — then replaces the Rejoindre screen with the workspace, so the home
    // page, alive underneath the whole time, never gets the return-from-push it would refresh on.
    // The bloc must react to the list changing on its own to put the new card on the grid.
    final bloc = buildBloc();
    await waitForState(bloc, (state) => state.recentProjects.isEmpty);

    final filePath = p.join(tempDir.path, "Joined.ocpt");
    await File(filePath).writeAsBytes(Uint8List(0));
    await propertiesManager.addRecentProject(
      OcptRecentProjectModel(
        path: filePath,
        name: "Joined",
        lastOpenedAt: DateTime.now(),
        episodeCount: 1,
      ),
    );

    final state = await waitForState(
      bloc,
      (state) => state.recentProjects.any((entry) => entry.project.path == filePath),
    );
    expect(state.recentProjects.single.project.name, "Joined");

    await bloc.close();
  });

  test('an import whose text cannot be written into the new project fails with ioError', () async {
    final failingManager = _ClosedAfterCreateProjectsManager(
      directory: tempDir,
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await failingManager.initLifeCycle();
    final routerManager = RecordingRouterManager();
    final bloc = OcptHomeBloc(
      propertiesManager: propertiesManager,
      projectsManager: failingManager,
      routerManager: routerManager,
      fileSelectorManager: const FileSelectorManager(),
      exportManager: FakeExportManager(
        importResult: const OcptImportedFountainModel(
          fountainText: "INT. HOUSE - DAY\n\nAction.\n",
          sourceFileName: "draft.fountain",
        ),
      ),
      syncManager: OcptSyncManager(
        projectsManager: projectsManager,
        propertiesManager: propertiesManager,
      ),
      relayHostManager: FakeRelayHostManager(),
    );

    bloc.add(
      const OcptHomeImportScreenplayRequestedEvent(
        screenplayFileTypeLabel: "Screenplay",
        projectFileTypeLabel: "Project",
      ),
    );
    await waitForState(bloc, (state) => state.isBusy);
    final state = await waitForState(bloc, (state) => !state.isBusy);

    expect(state.error, OcptProjectStatus.ioError);
    expect(routerManager.pushedRoute, isNull);

    await bloc.close();
  });

  test('imports a picked fountain file into a new project and navigates to the editor', () async {
    const importedText = "Title: My Movie\n\nINT. HOUSE - DAY\n\nAction.\n";
    final exportManager = FakeExportManager(
      importResult: const OcptImportedFountainModel(
        fountainText: importedText,
        sourceFileName: "draft.fountain",
      ),
    );
    final savedPath = p.join(tempDir.path, "My Movie.ocpt");
    final routerManager = RecordingRouterManager();

    final bloc = buildBloc(exportManager: exportManager, routerManager: routerManager);

    bloc.add(
      const OcptHomeImportScreenplayRequestedEvent(
        screenplayFileTypeLabel: "Screenplay",
        projectFileTypeLabel: "Project",
      ),
    );
    await waitForState(bloc, (state) => state.isBusy);
    final state = await waitForState(bloc, (state) => !state.isBusy);

    expect(state.error, isNull);
    expect(exportManager.lastFileTypeLabel, "Screenplay");
    expect(routerManager.pushedRoute, OcptRoute.workspace);

    final project = projectsManager.currentProject!;
    // The project's name — and, through freeNewProjectFilePath, its file's own name — comes
    // from the imported file's title page.
    expect(project.name, "My Movie");
    expect(project.path, savedPath);

    final storedText = await projectsManager.screenplayService
        .loadScreenplayText(database: project.database, screenplayId: project.primaryScreenplayId)
        .valueOrFail;
    expect(storedText, importedText);

    final snapshots = await (project.database.select(
      project.database.ocptScreenplaySnapshotsTable,
    )..orderBy([(row) => OrderingTerm.asc(row.createdAt)])).get();
    expect(snapshots.last.reason, OcptSnapshotReason.import);

    await bloc.close();
  });

  test('a cancelled screenplay file picker leaves the bloc idle and creates no project', () async {
    final exportManager = FakeExportManager();
    final bloc = buildBloc(exportManager: exportManager);

    bloc.add(
      const OcptHomeImportScreenplayRequestedEvent(
        screenplayFileTypeLabel: "Screenplay",
        projectFileTypeLabel: "Project",
      ),
    );
    await waitForState(bloc, (state) => state.isBusy);
    final state = await waitForState(bloc, (state) => !state.isBusy);

    expect(state.error, isNull);
    expect(projectsManager.currentProject, isNull);

    await bloc.close();
  });

  test('an unreadable screenplay file is stated and creates no project', () async {
    final exportManager = FakeExportManager(
      importStatus: OcptScreenplayImportStatus.unreadableFile,
    );
    final bloc = buildBloc(exportManager: exportManager);

    bloc.add(
      const OcptHomeImportScreenplayRequestedEvent(
        screenplayFileTypeLabel: "Screenplay",
        projectFileTypeLabel: "Project",
      ),
    );
    await waitForState(bloc, (state) => state.isBusy);
    final state = await waitForState(bloc, (state) => !state.isBusy);

    expect(state.screenplayImportError, OcptScreenplayImportStatus.unreadableFile);
    expect(state.error, isNull);
    // Nothing was read to seed a project with, so no project was ever created.
    expect(projectsManager.currentProject, isNull);

    bloc.add(const OcptHomeScreenplayImportErrorDismissedEvent());
    final dismissed = await waitForState(bloc, (state) => state.screenplayImportError == null);
    expect(dismissed.screenplayImportError, isNull);

    await bloc.close();
  });

  test('on mobile, a project named after a file that already exists gets "(2)" appended, and the '
      'existing file is left untouched', () async {
    final existingPath = p.join(tempDir.path, "Movie.ocpt");
    await File(existingPath).writeAsString("not a project");

    final bloc = buildBloc();

    bloc.add(const OcptHomeCreateProjectRequestedEvent(name: "Movie", fileTypeLabel: "Project"));
    await waitForState(bloc, (state) => state.isBusy);
    final state = await waitForState(bloc, (state) => !state.isBusy);

    expect(state.error, isNull);
    expect(await File(existingPath).readAsString(), "not a project");

    final project = projectsManager.currentProject!;
    expect(project.path, p.join(tempDir.path, "Movie (2).ocpt"));

    await bloc.close();
  });

  group("on desktop", () {
    test(
      "New project shows the save dialog and creates the project where the user picked",
      () async {
        final pickedPath = p.join(tempDir.path, "Wherever I Want.ocpt");
        final saveLocationService = RecordingSaveLocationService(saveLocationAnswer: pickedPath);
        final bloc = buildBloc(
          exportManager: FakeExportManager(
            isMobile: false,
            saveLocationService: saveLocationService,
          ),
        );

        bloc.add(
          const OcptHomeCreateProjectRequestedEvent(name: "Movie", fileTypeLabel: "Project"),
        );
        await waitForState(bloc, (state) => state.isBusy);
        final state = await waitForState(bloc, (state) => !state.isBusy);

        expect(state.error, isNull);
        expect(saveLocationService.askCount, 1);
        expect(saveLocationService.lastSuggestedFileName, "Movie.ocpt");
        expect(saveLocationService.lastInitialDirectory, isNotNull);
        final project = projectsManager.currentProject!;
        // The project's own name is what the user typed, not whichever file name they saved it
        // under.
        expect(project.name, "Movie");
        expect(project.path, pickedPath);

        await bloc.close();
      },
    );

    test("cancelling the New project save dialog creates nothing", () async {
      final saveLocationService = RecordingSaveLocationService();
      final bloc = buildBloc(
        exportManager: FakeExportManager(isMobile: false, saveLocationService: saveLocationService),
      );

      bloc.add(const OcptHomeCreateProjectRequestedEvent(name: "Movie", fileTypeLabel: "Project"));
      await waitForState(bloc, (state) => state.isBusy);
      final state = await waitForState(bloc, (state) => !state.isBusy);

      expect(state.error, isNull);
      expect(saveLocationService.askCount, 1);
      expect(projectsManager.currentProject, isNull);

      await bloc.close();
    });

    test(
      "importing a screenplay names the project after the file name saved in the dialog, not the "
      "screenplay's own suggested name",
      () async {
        const importedText = "Title: My Movie\n\nINT. HOUSE - DAY\n\nAction.\n";
        final pickedPath = p.join(tempDir.path, "Renamed On The Way Out.ocpt");
        final saveLocationService = RecordingSaveLocationService(saveLocationAnswer: pickedPath);
        final exportManager = FakeExportManager(
          importResult: const OcptImportedFountainModel(
            fountainText: importedText,
            sourceFileName: "draft.fountain",
          ),
          isMobile: false,
          saveLocationService: saveLocationService,
        );
        final bloc = buildBloc(exportManager: exportManager);

        bloc.add(
          const OcptHomeImportScreenplayRequestedEvent(
            screenplayFileTypeLabel: "Screenplay",
            projectFileTypeLabel: "Project",
          ),
        );
        await waitForState(bloc, (state) => state.isBusy);
        final state = await waitForState(bloc, (state) => !state.isBusy);

        expect(state.error, isNull);
        // Suggested from the title page ("My Movie"), but the save dialog's own picked file name
        // ("Renamed On The Way Out") is what the user actually chose to call it.
        expect(saveLocationService.lastSuggestedFileName, "My Movie.ocpt");
        final project = projectsManager.currentProject!;
        expect(project.name, "Renamed On The Way Out");
        expect(project.path, pickedPath);

        await bloc.close();
      },
    );

    test("cancelling the import's save dialog creates nothing", () async {
      const importedText = "Title: My Movie\n\nINT. HOUSE - DAY\n\nAction.\n";
      final saveLocationService = RecordingSaveLocationService();
      final exportManager = FakeExportManager(
        importResult: const OcptImportedFountainModel(
          fountainText: importedText,
          sourceFileName: "draft.fountain",
        ),
        isMobile: false,
        saveLocationService: saveLocationService,
      );
      final bloc = buildBloc(exportManager: exportManager);

      bloc.add(
        const OcptHomeImportScreenplayRequestedEvent(
          screenplayFileTypeLabel: "Screenplay",
          projectFileTypeLabel: "Project",
        ),
      );
      await waitForState(bloc, (state) => state.isBusy);
      final state = await waitForState(bloc, (state) => !state.isBusy);

      expect(state.error, isNull);
      expect(saveLocationService.askCount, 1);
      expect(projectsManager.currentProject, isNull);

      await bloc.close();
    });
  });

  group("how a project card says its project is shared", () {
    /// Create a project at `<tempDir>/<name>.ocpt`, close it and write one pairing row into it.
    Future<String> pairedProject(String name, {required String relayBaseUrl}) async {
      final path = p.join(tempDir.path, "$name.ocpt");
      await projectsManager.createProject(name: name, filePath: path);
      await projectsManager.closeCurrentProject().okOrFail;
      sqlite3.open(path)
        ..execute("INSERT INTO sync_pairings (project_id, relay_base_url) VALUES (?, ?)", [
          "relay-$name",
          relayBaseUrl,
        ])
        ..dispose();

      return path;
    }

    test("each entry carries how its file is shared", () async {
      final plainPath = p.join(tempDir.path, "plain.ocpt");
      await projectsManager.createProject(name: "Plain", filePath: plainPath);
      await projectsManager.closeCurrentProject().okOrFail;
      final syncedPath = await pairedProject("synced", relayBaseUrl: "https://relay.example.org/");
      final hostedPath = await pairedProject("hosted", relayBaseUrl: "http://localhost:4000");
      File(p.setExtension(hostedPath, ".relay.sqlite")).writeAsStringSync("");

      final bloc = buildBloc();
      final state = await waitForState(bloc, (state) => state.recentProjects.length == 3);

      OcptHomeRecentProjectEntry entryFor(String path) =>
          state.recentProjects.singleWhere((entry) => entry.project.path == path);

      expect(entryFor(plainPath).sharing, OcptProjectSharing.none);
      expect(entryFor(plainPath).relayProjectId, isNull);
      expect(entryFor(syncedPath).sharing, OcptProjectSharing.synced);
      expect(entryFor(syncedPath).relayProjectId, "relay-synced");
      expect(entryFor(hostedPath).sharing, OcptProjectSharing.hosted);
      expect(entryFor(hostedPath).relayProjectId, "relay-hosted");

      await bloc.close();
    });

    test("the online project follows the host manager's stream", () async {
      await pairedProject("hosted", relayBaseUrl: "http://localhost:4000");
      final hostManager = FakeRelayHostManager();
      final bloc = buildBloc(relayHostManager: hostManager);
      await waitForState(bloc, (state) => state.recentProjects.isNotEmpty);
      expect(bloc.state.onlineHostedProjectId, isNull);

      hostManager.emit(
        OcptRelayHostOnline(
          lanBaseUri: Uri.parse("http://192.168.1.2:4000"),
          enrolmentSecret: "secret",
        ),
        hostedProjectId: "relay-hosted",
      );
      await waitForState(bloc, (state) => state.onlineHostedProjectId == "relay-hosted");

      hostManager.emit(const OcptRelayHostStopped());
      await waitForState(bloc, (state) => state.onlineHostedProjectId == null);

      await bloc.close();
    });

    test("a relay already online when the list loads is carried by the first state", () async {
      await pairedProject("hosted", relayBaseUrl: "http://localhost:4000");
      final hostManager = FakeRelayHostManager()
        ..emit(
          OcptRelayHostOnline(
            lanBaseUri: Uri.parse("http://192.168.1.2:4000"),
            enrolmentSecret: "secret",
          ),
          hostedProjectId: "relay-hosted",
        );

      final bloc = buildBloc(relayHostManager: hostManager);
      final state = await waitForState(bloc, (state) => state.recentProjects.isNotEmpty);

      expect(state.onlineHostedProjectId, "relay-hosted");

      await bloc.close();
    });
  });
}
