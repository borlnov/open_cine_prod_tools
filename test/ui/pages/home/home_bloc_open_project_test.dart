// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_relay_host_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_file_verdict.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_notice_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_event.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_recent_project_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_package_events.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../../ocpt_result_expectations.dart';
import 'home_bloc_test_doubles.dart';

/// Run the tests of the home bloc opening a project: a file from another build, and the entries of
/// a project card that open the project on another screen than the workspace.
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
    fileSelectorManager: fileSelectorManager ?? FileSelectorManager(),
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

  group("a project file from another build", () {
    // The older-file migration flow could not be exercised at schema version 1: ADR 0029 squashed
    // the pre-stable chain, so no schema below the current one existed then (currentSchemaVersion -
    // 1 was 0, which reads as an unreadable/foreign file, not an older one). Schema version 2
    // (`OcptSyncRelayCursorsTable`) is the first real `onUpgrade` step since, which is what
    // reactivates the two tests below: `createProjectAtPreviousFormat` undoes exactly that step's
    // own addition, so whichever schema step is newest has to keep this helper in sync with what it
    // actually adds, or these tests fail loudly instead of proving anything. The same limitation is
    // why the pre-release "at your own risk" migration wording has no test here: it only replaces
    // the migration message, which these two skips already keep untested.
    const olderFileFlowSkip = OcptProjectDatabase.currentSchemaVersion < 2;

    /// The format a file one step behind this build states.
    final previousSchemaVersion = OcptProjectDatabase.currentSchemaVersion - 1;

    /// Creates a project at [filePath] and hands it back as the previous build would have left
    /// it: the latest schema step's own additions taken back out, and the format number with
    /// them.
    ///
    /// The additions really are undone rather than the number merely relabelled, so the migration
    /// the user is about to confirm is one that actually runs.
    Future<void> createProjectAtPreviousFormat(String filePath) async {
      await projectsManager.createProject(name: "My Movie", filePath: filePath);
      await projectsManager.closeCurrentProject().okOrFail;

      final database = sqlite3.open(filePath);
      database
        // Schema version 3's own addition undoes `shot_characters`' reshape from
        // `{shotId, characterName}` to `{shotId, roleId}`
        // (`docs/adr/0030-a-shots-characters-are-the-productions-roles.md`); the table is empty on
        // a freshly created project, so a plain drop-and-recreate loses nothing.
        ..execute("DROP TABLE shot_characters")
        ..execute(
          'CREATE TABLE "shot_characters" ("shot_id" TEXT NOT NULL REFERENCES shots (id), '
          '"character_name" TEXT NOT NULL, "position" INTEGER NOT NULL, '
          '"sort_key" TEXT NOT NULL DEFAULT \'\', '
          '"is_deleted" INTEGER NOT NULL DEFAULT 0 CHECK ("is_deleted" IN (0, 1)), '
          'PRIMARY KEY ("shot_id", "character_name"))',
        )
        // Schema version 7's own addition: the two columns a shot gained.
        ..execute("ALTER TABLE shots DROP COLUMN is_mos")
        ..execute("ALTER TABLE shots DROP COLUMN sound_only_kind")
        ..execute("PRAGMA user_version = $previousSchemaVersion")
        ..dispose();
    }

    /// Creates a project at [filePath] and stamps a format no build of this app writes yet onto
    /// it, which is all a file from the future has to state to be refused.
    Future<void> createProjectFromTheFuture(String filePath) async {
      await projectsManager.createProject(name: "My Movie", filePath: filePath);
      await projectsManager.closeCurrentProject().okOrFail;

      final database = sqlite3.open(filePath);
      database
        ..execute("PRAGMA user_version = ${OcptProjectDatabase.currentSchemaVersion + 1}")
        ..dispose();
    }

    test("an older one raises the migration question instead of opening", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectAtPreviousFormat(filePath);
      final bloc = buildBloc();

      bloc.add(OcptHomeOpenProjectRequestedEvent(filePath: filePath, fileTypeLabel: "Project"));
      final state = await waitForState(bloc, (state) => state.pendingFileCompatibility != null);

      final compatibility = state.pendingFileCompatibility!;
      expect(compatibility.verdict, OcptProjectFileVerdict.older);
      expect(compatibility.filePath, filePath);
      expect(compatibility.suggestedBackupPath, isNotNull);
      expect(state.isBusy, isFalse);
      expect(state.error, isNull);
      expect(projectsManager.currentProject, isNull);

      await bloc.close();
    }, skip: olderFileFlowSkip);

    test("answering the question opens it, and the copy is where it was promised", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectAtPreviousFormat(filePath);
      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(OcptHomeOpenProjectRequestedEvent(filePath: filePath, fileTypeLabel: "Project"));
      final asked = await waitForState(bloc, (state) => state.pendingFileCompatibility != null);
      final backupPath = asked.pendingFileCompatibility!.suggestedBackupPath!;

      // What the page dispatches once the user has confirmed the dialog.
      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          allowMigration: true,
        ),
      );
      await waitForState(bloc, (state) => state.isBusy);
      await waitForState(bloc, (state) => !state.isBusy);

      expect(projectsManager.currentProject?.path, filePath);
      expect(routerManager.pushedRoute, OcptRoute.workspace);
      expect(File(backupPath).existsSync(), isTrue);

      await bloc.close();
    }, skip: olderFileFlowSkip);

    group("brought onto a phone by an import", () {
      late String filePath;
      late OcptHomeBloc bloc;

      setUp(() async {
        final folder = Directory(p.join(tempDir.path, "My Movie"))..createSync();
        filePath = p.join(folder.path, "My Movie.ocpt");
        await createProjectAtPreviousFormat(filePath);
        bloc = buildBloc();
        bloc.add(
          OcptHomeOpenProjectRequestedEvent(
            filePath: filePath,
            fileTypeLabel: "Project",
            importedFolder: folder.path,
          ),
        );
        await waitForState(bloc, (state) => state.pendingFileCompatibility != null);
        bloc.add(const OcptHomeFileCompatibilityStatedEvent());
        await waitForState(bloc, (state) => state.pendingFileCompatibility == null);
      });

      tearDown(() => bloc.close());

      test("is taken back off it when the question is declined", () async {
        bloc.add(const OcptHomeImportedFolderStatedEvent());
        await waitForState(bloc, (state) => state.broughtProjectPath == null);

        expect(Directory(p.dirname(filePath)).existsSync(), isFalse);
        expect(tempDir.existsSync(), isTrue);
      });

      test("stays when the question is answered", () async {
        bloc.add(
          OcptHomeOpenProjectRequestedEvent(
            filePath: filePath,
            fileTypeLabel: "Project",
            allowMigration: true,
          ),
        );
        await waitForState(bloc, (state) => state.isBusy);
        final state = await waitForState(bloc, (state) => !state.isBusy);

        expect(projectsManager.currentProject?.path, filePath);
        expect(state.broughtProjectPath, isNull);
      });
    });

    test("answering the question asked on the way to the settings opens the settings", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectAtPreviousFormat(filePath);
      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          destination: OcptRoute.projectSettings,
        ),
      );
      await waitForState(bloc, (state) => state.pendingFileCompatibility != null);
      expect(routerManager.pushedRoute, isNull);

      // The answer is a plain open of the same file: it goes where the first one was going.
      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          allowMigration: true,
        ),
      );
      await waitForState(bloc, (state) => state.isBusy);
      await waitForState(bloc, (state) => !state.isBusy);

      expect(projectsManager.currentProject?.path, filePath);
      expect(routerManager.pushedRoute, OcptRoute.projectSettings);

      await bloc.close();
    }, skip: olderFileFlowSkip);

    test("a question left unanswered sends no later open to the settings", () async {
      final olderPath = p.join(tempDir.path, "older.ocpt");
      await createProjectAtPreviousFormat(olderPath);
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await projectsManager.createProject(name: "My Movie", filePath: filePath);
      await projectsManager.closeCurrentProject().okOrFail;
      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: olderPath,
          fileTypeLabel: "Project",
          destination: OcptRoute.projectSettings,
        ),
      );
      await waitForState(bloc, (state) => state.pendingFileCompatibility != null);
      bloc.add(const OcptHomeFileCompatibilityStatedEvent());

      bloc.add(OcptHomeOpenProjectRequestedEvent(filePath: filePath, fileTypeLabel: "Project"));
      await waitForState(bloc, (state) => state.isBusy);
      await waitForState(bloc, (state) => !state.isBusy);

      expect(routerManager.pushedRoute, OcptRoute.workspace);

      await bloc.close();
    }, skip: olderFileFlowSkip);

    test("the folder an import landed in is stated once the project is open, not before", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectAtPreviousFormat(filePath);
      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(
        exportManager: FakeExportManager(isMobile: false),
        routerManager: routerManager,
      );
      final states = <OcptHomeState>[];
      final subscription = bloc.stream.listen(states.add);

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          importedFolder: "/landed",
        ),
      );
      final asked = await waitForState(bloc, (state) => state.pendingFileCompatibility != null);

      // The migration question is up: nothing is said yet, the folder waits in the state.
      expect(asked.projectPackageNotice, isNull);
      expect(asked.importedFolder, "/landed");
      expect(states.where((state) => state.projectPackageNotice != null), isEmpty);

      // The answer is a plain open of the same file: it keeps the folder, and the notice comes
      // with the open project.
      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          allowMigration: true,
        ),
      );
      while (routerManager.pushedRoute == null) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final opened = states.firstWhere(
        (state) => state.projectPackageNotice?.kind == OcptProjectPackageNoticeKind.importedInto,
      );

      expect(opened.projectPackageNotice?.path, "/landed");
      expect(opened.importedFolder, isNull);
      expect(projectsManager.currentProject?.path, filePath);

      await subscription.cancel();
      await bloc.close();
    }, skip: olderFileFlowSkip);

    test("on a phone, the folder an import landed in is not stated", () async {
      final path = p.join(tempDir.path, "imported.ocpt");
      await projectsManager.createProject(name: "Imported", filePath: path);
      await projectsManager.closeCurrentProject().okOrFail;
      final bloc = buildBloc();

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: path,
          fileTypeLabel: "Project",
          importedFolder: tempDir.path,
        ),
      );
      await waitForState(bloc, (state) => state.isBusy);
      final state = await waitForState(bloc, (state) => !state.isBusy);

      expect(projectsManager.currentProject?.path, path);
      expect(state.projectPackageNotice, isNull);

      await bloc.close();
    });

    test("a question the page stated is followed by the folder once it is closed", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectAtPreviousFormat(filePath);
      final bloc = buildBloc(exportManager: FakeExportManager(isMobile: false));

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          importedFolder: "/landed",
        ),
      );
      final asked = await waitForState(bloc, (state) => state.pendingFileCompatibility != null);
      expect(asked.projectPackageNotice, isNull);

      bloc.add(const OcptHomeImportedFolderStatedEvent());
      final stated = await waitForState(bloc, (state) => state.projectPackageNotice != null);

      expect(stated.projectPackageNotice?.path, "/landed");
      expect(stated.importedFolder, isNull);

      // A later open is another one: it owes nothing of the import.
      bloc.add(const OcptProjectPackageNoticeDismissedEvent());
      bloc.add(OcptHomeOpenProjectRequestedEvent(filePath: filePath, fileTypeLabel: "Project"));
      final again = await waitForState(
        bloc,
        (state) => state.pendingFileCompatibility != null && state.projectPackageNotice == null,
      );
      expect(again.importedFolder, isNull);

      await bloc.close();
    }, skip: olderFileFlowSkip);

    test("a refused file's folder is stated only once the page says so", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectFromTheFuture(filePath);
      final bloc = buildBloc(exportManager: FakeExportManager(isMobile: false));

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          importedFolder: "/landed",
        ),
      );
      final refused = await waitForState(bloc, (state) => state.pendingFileCompatibility != null);
      expect(refused.projectPackageNotice, isNull);

      bloc.add(const OcptHomeImportedFolderStatedEvent());
      final stated = await waitForState(bloc, (state) => state.projectPackageNotice != null);

      expect(stated.projectPackageNotice?.path, "/landed");

      await bloc.close();
    });

    test("a failed open states the folder beside its error", () async {
      final filePath = p.join(tempDir.path, "missing.ocpt");
      final bloc = buildBloc(exportManager: FakeExportManager(isMobile: false));

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          importedFolder: "/landed",
        ),
      );
      final failed = await waitForState(bloc, (state) => state.error != null);

      expect(failed.projectPackageNotice?.path, "/landed");
      expect(failed.importedFolder, isNull);

      await bloc.close();
    });

    test("a newer one is raised as a refusal, and nothing is opened", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectFromTheFuture(filePath);
      await propertiesManager.deleteAll();
      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(OcptHomeOpenProjectRequestedEvent(filePath: filePath, fileTypeLabel: "Project"));
      final state = await waitForState(bloc, (state) => state.pendingFileCompatibility != null);

      expect(state.pendingFileCompatibility!.verdict, OcptProjectFileVerdict.newer);
      expect(state.error, isNull, reason: "a refusal is stated by the dialog, not by a SnackBar");
      expect(projectsManager.currentProject, isNull);
      expect(routerManager.pushedRoute, isNull);

      await bloc.close();
    });

    /// Creates a project at [filePath], then stamps a different development build's version onto
    /// its writer identity column, leaving the schema version exactly at this build's own — which
    /// is all a file written by another pre-release has to state to be refused. This does not need
    /// an older schema to exist, unlike the two tests above.
    Future<void> createProjectWrittenByAnotherDevBuild(String filePath) async {
      await projectsManager.createProject(name: "My Movie", filePath: filePath);
      await projectsManager.closeCurrentProject().okOrFail;

      final database = sqlite3.open(filePath);
      database
        ..execute("UPDATE project_info SET migrated_by_app_version = ?", ["0.9.0-alpha.7"])
        ..dispose();
    }

    test("a foreign development build is raised as a refusal naming it", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectWrittenByAnotherDevBuild(filePath);
      await propertiesManager.deleteAll();
      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(OcptHomeOpenProjectRequestedEvent(filePath: filePath, fileTypeLabel: "Project"));
      final state = await waitForState(bloc, (state) => state.pendingFileCompatibility != null);

      final compatibility = state.pendingFileCompatibility!;
      expect(compatibility.verdict, OcptProjectFileVerdict.foreignDevBuild);
      expect(compatibility.migratedByAppVersion, "0.9.0-alpha.7");
      expect(state.error, isNull, reason: "a refusal is stated by the dialog, not by a SnackBar");
      expect(projectsManager.currentProject, isNull);
      expect(routerManager.pushedRoute, isNull);

      await bloc.close();
    });

    test(
      "the manager's own re-check reports the foreign-dev-build status rather than migrating it",
      () async {
        final filePath = p.join(tempDir.path, "movie.ocpt");
        await createProjectWrittenByAnotherDevBuild(filePath);
        final bloc = buildBloc();

        // `allowMigration: true` is what the page dispatches once a genuinely *older* file's
        // migration has been confirmed; the bloc's own gate only stands in front of a plain open,
        // so this is what exercises `OcptProjectsManager.openProject`'s own re-check for a file
        // that turns out to be a foreign development build instead — feasible without an actually
        // older schema, unlike the migration wording itself (still gated by `olderFileFlowSkip`
        // above).
        bloc.add(
          OcptHomeOpenProjectRequestedEvent(
            filePath: filePath,
            fileTypeLabel: "Project",
            allowMigration: true,
          ),
        );
        final state = await waitForState(bloc, (state) => state.error != null);

        expect(state.error, OcptProjectStatus.foreignDevBuildFormat);
        expect(projectsManager.currentProject, isNull);

        await bloc.close();
      },
    );

    test("the question is cleared once the page has stated it", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await createProjectFromTheFuture(filePath);
      final bloc = buildBloc();

      bloc.add(OcptHomeOpenProjectRequestedEvent(filePath: filePath, fileTypeLabel: "Project"));
      await waitForState(bloc, (state) => state.pendingFileCompatibility != null);

      bloc.add(const OcptHomeFileCompatibilityStatedEvent());
      final state = await waitForState(bloc, (state) => state.pendingFileCompatibility == null);

      expect(state.pendingFileCompatibility, isNull);

      await bloc.close();
    });

    test(
      "the recent projects list carries each entry's own probed verdict, for the card badge",
      () async {
        final currentPath = p.join(tempDir.path, "current.ocpt");
        await projectsManager.createProject(name: "Current", filePath: currentPath);
        await projectsManager.closeCurrentProject().okOrFail;

        final olderPath = p.join(tempDir.path, "older.ocpt");
        await createProjectAtPreviousFormat(olderPath);

        final newerPath = p.join(tempDir.path, "newer.ocpt");
        await createProjectFromTheFuture(newerPath);

        final foreignDevBuildPath = p.join(tempDir.path, "foreign-dev-build.ocpt");
        await createProjectWrittenByAnotherDevBuild(foreignDevBuildPath);

        final missingPath = p.join(tempDir.path, "gone.ocpt");
        await propertiesManager.addRecentProject(
          OcptRecentProjectModel(path: missingPath, name: "Gone", lastOpenedAt: DateTime.utc(2026)),
        );

        final bloc = buildBloc();
        final state = await waitForState(bloc, (state) => state.recentProjects.length == 5);

        OcptHomeRecentProjectEntry entryFor(String path) =>
            state.recentProjects.singleWhere((entry) => entry.project.path == path);

        expect(entryFor(currentPath).verdict, OcptProjectFileVerdict.current);
        expect(entryFor(newerPath).verdict, OcptProjectFileVerdict.newer);
        expect(entryFor(foreignDevBuildPath).verdict, OcptProjectFileVerdict.foreignDevBuild);
        expect(entryFor(missingPath).exists, isFalse);
        expect(entryFor(missingPath).verdict, isNull);

        await bloc.close();
      },
    );

    test(
      "an older file's verdict is carried too, though it draws no badge on the card itself",
      () async {
        final olderPath = p.join(tempDir.path, "older.ocpt");
        await createProjectAtPreviousFormat(olderPath);

        final bloc = buildBloc();
        final state = await waitForState(bloc, (state) => state.recentProjects.isNotEmpty);

        expect(state.recentProjects.single.verdict, OcptProjectFileVerdict.older);

        await bloc.close();
      },
      skip: olderFileFlowSkip,
    );
  });

  group("a project card's Project settings", () {
    test("opens the project and pushes its settings instead of the workspace", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await projectsManager.createProject(name: "My Movie", filePath: filePath);
      await projectsManager.closeCurrentProject().okOrFail;

      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          destination: OcptRoute.projectSettings,
        ),
      );
      await waitForState(bloc, (state) => state.isBusy);
      final state = await waitForState(bloc, (state) => !state.isBusy);

      expect(state.error, isNull);
      expect(projectsManager.currentProject?.path, filePath);
      expect(routerManager.pushedRoute, OcptRoute.projectSettings);

      await bloc.close();
    });

    test("shows on the card the name given in the settings", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await projectsManager.createProject(name: "My Movie", filePath: filePath);
      await projectsManager.closeCurrentProject().okOrFail;

      final bloc = buildBloc(
        routerManager: RecordingRouterManager(
          whilePushed: () => projectsManager.renameCurrentProject("Renamed").okOrFail,
        ),
      );
      bloc.add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: filePath,
          fileTypeLabel: "Project",
          destination: OcptRoute.projectSettings,
        ),
      );
      final state = await waitForState(
        bloc,
        (state) => state.recentProjects.any((entry) => entry.project.name == "Renamed"),
      );

      expect(state.recentProjects.single.project.path, filePath);

      await bloc.close();
    });
  });

  group("a project card's Partager / Synchroniser…", () {
    test("opens the project and pushes the Partager screen instead of the workspace", () async {
      final filePath = p.join(tempDir.path, "movie.ocpt");
      await projectsManager.createProject(name: "My Movie", filePath: filePath);
      await projectsManager.closeCurrentProject().okOrFail;

      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(OcptHomeShareProjectRequestedEvent(filePath: filePath));
      await waitForState(bloc, (state) => state.isBusy);
      final state = await waitForState(bloc, (state) => !state.isBusy);

      expect(state.error, isNull);
      expect(projectsManager.currentProject?.path, filePath);
      expect(routerManager.pushedRoute, OcptRoute.sharing);

      await bloc.close();
    });

    test("a project that fails to open raises the error and navigates nowhere", () async {
      final filePath = p.join(tempDir.path, "does-not-exist.ocpt");
      final routerManager = RecordingRouterManager();
      final bloc = buildBloc(routerManager: routerManager);

      bloc.add(OcptHomeShareProjectRequestedEvent(filePath: filePath));
      await waitForState(bloc, (state) => state.isBusy);
      final state = await waitForState(bloc, (state) => !state.isBusy);

      expect(state.error, isNotNull);
      expect(projectsManager.currentProject, isNull);
      expect(routerManager.pushedRoute, isNull);

      await bloc.close();
    });
  });
}
