// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_status.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../ocpt_result_expectations.dart';

/// Run the tests of renaming the open project and of reading its name again.
void main() {
  late OcptPropertiesManager propertiesManager;
  late Directory tempDir;
  late OcptProjectsManager manager;
  late String filePath;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    tempDir = await Directory.systemTemp.createTemp('ocpt_projects_manager_rename_test_');
    filePath = p.join(tempDir.path, 'movie.ocpt');
    manager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => 'en',
    );
    await manager.initLifeCycle();
    await manager.createProject(name: 'My Movie', filePath: filePath);
  });

  tearDown(() async {
    await manager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Get the live and deleted `project_names` rows of the open project's file.
  Future<List<OcptProjectNameRow>> nameRows() {
    final database = manager.currentProject!.fileDatabase;

    return database.select(database.ocptProjectNamesTable).get();
  }

  group('renameCurrentProject', () {
    test('trims the name, writes a stamped row and publishes the project under it', () async {
      final emitted = <OcptOpenProjectModel?>[];
      final subscription = manager.currentProjectStream.listen(emitted.add);
      final before = manager.currentProject!;

      await manager.renameCurrentProject('  Les Vagues  ').okOrFail;
      await Future<void>.delayed(Duration.zero);

      final after = manager.currentProject!;
      expect(after.name, 'Les Vagues');
      expect(after.path, before.path);
      expect(after.primaryScreenplayId, before.primaryScreenplayId);
      expect(identical(after.database, before.database), isTrue);
      expect(identical(after.fileDatabase, before.fileDatabase), isTrue);
      expect(emitted.map((project) => project?.name), ['Les Vagues']);

      final rows = await nameRows();
      expect(rows, hasLength(1));
      expect(rows.single.id, OcptProjectNameService.rowId());
      expect(rows.single.name, 'Les Vagues');
      expect(rows.single.isDeleted, isFalse);

      final database = after.fileDatabase;
      final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
      expect(
        stamps.where((stamp) => stamp.targetTableName == 'project_names'),
        isNotEmpty,
        reason: 'the row is stamped, so that it reaches the other devices',
      );

      // The name the project was created with stays where it was.
      final info = await database.select(database.ocptProjectInfoTable).getSingle();
      expect(info.name, 'My Movie');
      await subscription.cancel();
    });

    test('a blank name and an unchanged name write nothing and publish nothing', () async {
      final emitted = <OcptOpenProjectModel?>[];
      final subscription = manager.currentProjectStream.listen(emitted.add);

      await manager.renameCurrentProject('   ').okOrFail;
      await manager.renameCurrentProject('My Movie').okOrFail;
      await manager.renameCurrentProject(' My Movie ').okOrFail;
      await Future<void>.delayed(Duration.zero);

      expect(await nameRows(), isEmpty);
      expect(emitted, isEmpty);
      expect(manager.currentProject!.name, 'My Movie');
      await subscription.cancel();
    });

    test('renaming back to the creation name is a rename like another', () async {
      await manager.renameCurrentProject('Les Vagues').okOrFail;
      await manager.renameCurrentProject('My Movie').okOrFail;

      expect(manager.currentProject!.name, 'My Movie');
      expect((await nameRows()).single.name, 'My Movie');
    });

    test('a reopened project shows the new name, and so does its recent entry', () async {
      await manager.renameCurrentProject('Les Vagues').okOrFail;
      await manager.closeCurrentProject().okOrFail;

      final reopened = await manager.openProject(filePath: filePath);

      expect(reopened.status, OcptProjectStatus.ok);
      expect(reopened.value!.name, 'Les Vagues');
      final recents = await propertiesManager.recentProjects.loadOrNull();
      expect(recents!.single.name, 'Les Vagues');
    });

    test('updates the recent entry in place, keeping its position and its date', () async {
      final other = p.join(tempDir.path, 'other.ocpt');
      await manager.createProject(name: 'Other', filePath: other);
      await manager.openProject(filePath: filePath);
      // Two entries, the project open last on top: put the date of the open one back in the past.
      final before = (await propertiesManager.recentProjects.loadOrNull())!;
      final index = before.indexWhere((entry) => entry.path == filePath);
      final stale = [...before];
      stale[index] = OcptRecentProjectModel(
        path: filePath,
        name: before[index].name,
        lastOpenedAt: DateTime(2020),
        episodeCount: before[index].episodeCount,
      );
      await propertiesManager.recentProjects.store(stale);

      await manager.renameCurrentProject('Les Vagues').okOrFail;

      final after = (await propertiesManager.recentProjects.loadOrNull())!;
      expect(after.map((entry) => entry.path), stale.map((entry) => entry.path));
      expect(after[index].name, 'Les Vagues');
      expect(after[index].lastOpenedAt, DateTime(2020));
      expect(after[index].episodeCount, stale[index].episodeCount);
      expect(after[1 - index].name, stale[1 - index].name);
    });

    test('is refused under a read-only preview, which stays on screen', () async {
      final version = await manager.createProjectVersion(name: 'v1', note: '').valueOrFail;
      await manager.previewVersion(version.id).maybeValueOrFail;

      await manager.renameCurrentProject('Les Vagues').okOrFail;

      expect(manager.currentProject!.name, 'My Movie');
      expect(manager.currentProject!.isReadOnly, isTrue);
      expect(await nameRows(), isEmpty);
    });

    test('does nothing while no project is open', () async {
      await manager.closeCurrentProject().okOrFail;

      await manager.renameCurrentProject('Les Vagues').okOrFail;
      await manager.refreshCurrentProjectName().okOrFail;

      expect(manager.currentProject, isNull);
    });
  });

  group('refreshCurrentProjectName', () {
    /// Write the one `project_names` row of the open project the way the sync applies it.
    Future<void> receiveName(String name) async {
      final database = manager.currentProject!.fileDatabase;
      await database
          .into(database.ocptProjectNamesTable)
          .insertOnConflictUpdate(
            OcptProjectNamesTableCompanion.insert(id: OcptProjectNameService.rowId(), name: name),
          );
    }

    test('publishes the project under a name that arrived, with the recent entry', () async {
      final emitted = <OcptOpenProjectModel?>[];
      final subscription = manager.currentProjectStream.listen(emitted.add);

      await receiveName('Les Vagues');
      await manager.refreshCurrentProjectName().okOrFail;
      await Future<void>.delayed(Duration.zero);

      expect(manager.currentProject!.name, 'Les Vagues');
      expect(emitted.map((project) => project?.name), ['Les Vagues']);
      expect((await propertiesManager.recentProjects.loadOrNull())!.single.name, 'Les Vagues');

      // Reading it again finds nothing new to publish.
      await manager.refreshCurrentProjectName().okOrFail;
      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));
      await subscription.cancel();
    });

    test('a blank or deleted name leaves the creation name', () async {
      await receiveName('   ');
      await manager.refreshCurrentProjectName().okOrFail;
      expect(manager.currentProject!.name, 'My Movie');

      await receiveName('Les Vagues');
      await manager.refreshCurrentProjectName().okOrFail;
      final database = manager.currentProject!.fileDatabase;
      await (database.update(database.ocptProjectNamesTable))
          .write(const OcptProjectNamesTableCompanion(isDeleted: Value(true)));
      await manager.refreshCurrentProjectName().okOrFail;

      expect(manager.currentProject!.name, 'My Movie');
    });

    test('a name that arrived during a version preview does not leave the preview', () async {
      final version = await manager.createProjectVersion(name: 'v1', note: '').valueOrFail;
      await manager.previewVersion(version.id).maybeValueOrFail;
      final previewing = manager.currentProject!;

      await receiveName('Les Vagues');
      await manager.refreshCurrentProjectName().okOrFail;

      final after = manager.currentProject!;
      expect(after.name, 'Les Vagues');
      expect(after.isReadOnly, isTrue);
      expect(after.previewedVersion, version);
      expect(identical(after.database, previewing.database), isTrue);
      expect(identical(after.fileDatabase, previewing.fileDatabase), isTrue);

      await manager.exitPreview().okOrFail;
      expect(manager.currentProject!.name, 'Les Vagues');
    });
  });

  group('around a rename', () {
    test('restoring an older version leaves the name alone', () async {
      final version = await manager.createProjectVersion(name: 'v1', note: '').valueOrFail;
      await manager.renameCurrentProject('Les Vagues').okOrFail;

      final status = await manager.restoreProjectVersion(
        versionId: version.id,
        safetyVersionName: 'Before restoring v1',
      );

      expect(status, OcptProjectRestoreStatus.ok);
      expect(manager.currentProject!.name, 'Les Vagues');
      final rows = await nameRows();
      expect(rows.single.name, 'Les Vagues');
      expect(rows.single.isDeleted, isFalse);
    });

    test('a version created after a rename leaves the name out of its payload', () async {
      await manager.renameCurrentProject('Les Vagues').okOrFail;

      final first = await manager.createProjectVersion(name: 'v1', note: '').valueOrFail;
      await manager.renameCurrentProject('Les Vagues II').okOrFail;
      final state = await manager.captureWorkingCopyState().valueOrFail;

      // The name is no part of what a version holds: renaming leaves the working copy matching it.
      expect(state.baseVersionId, first.id);
      expect(state.isModifiedSinceBase, isFalse);
    });

    test('moving the project keeps the name, and so does leaving a preview', () async {
      await manager.renameCurrentProject('Les Vagues').okOrFail;
      final moved = await manager.moveCurrentProject(newFilePath: p.join(tempDir.path, 'm.ocpt'));
      expect(moved.value!.name, 'Les Vagues');

      final version = await manager.createProjectVersion(name: 'v1', note: '').valueOrFail;
      await manager.previewVersion(version.id).maybeValueOrFail;
      expect(manager.currentProject!.name, 'Les Vagues');
      await manager.exitPreview().okOrFail;

      expect(manager.currentProject!.name, 'Les Vagues');
    });

    test('a rename that arrives while a preview is entered is not undone by it', () async {
      final version = await manager.createProjectVersion(name: 'v1', note: '').valueOrFail;

      final previewing = manager.previewVersion(version.id);
      final renaming = manager.renameCurrentProject('Les Vagues');
      await Future.wait([previewing, renaming]);

      expect(manager.currentProject!.isReadOnly, isTrue);
      expect(manager.currentProject!.name, 'Les Vagues');
    });

    test('a rename that arrives while a version is restored is not undone by it', () async {
      final version = await manager.createProjectVersion(name: 'v1', note: '').valueOrFail;

      final restoring = manager.restoreProjectVersion(
        versionId: version.id,
        safetyVersionName: 'Before restoring v1',
      );
      final renaming = manager.renameCurrentProject('Les Vagues');
      await Future.wait([restoring, renaming]);

      expect(manager.currentProject!.name, 'Les Vagues');
    });

    test(
      'a rename that arrives while the project is moved leaves it under the name its file holds',
      () async {
        final moving = manager.moveCurrentProject(newFilePath: p.join(tempDir.path, 'm.ocpt'));
        final renaming = manager.renameCurrentProject('Les Vagues');
        await Future.wait([moving, renaming]);

        final project = manager.currentProject!;
        final held = await manager.projectNameService.loadName(database: project.fileDatabase);
        expect(project.name, held.value);
      },
    );

    test('a package carries the new name, and the imported project goes by it', () async {
      await manager.renameCurrentProject('Les Vagues').okOrFail;
      await manager.closeCurrentProject().okOrFail;
      final packagePath = p.join(tempDir.path, 'package.ocptpkg');

      final exported = await manager.exportProjectPackage(
        projectFilePath: filePath,
        projectName: 'Les Vagues',
        packageFilePath: packagePath,
      );
      expect(exported.status.isSuccess, isTrue);

      final archive = ZipDecoder().decodeStream(InputFileStream(packagePath));
      final manifest = archive.files.firstWhere((entry) => entry.name == 'manifest.json');
      expect(String.fromCharCodes(manifest.readBytes()!), contains('Les Vagues'));

      final importsParent = Directory(p.join(tempDir.path, 'imports'))..createSync();
      final imported = await manager.importProjectPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: importsParent.path,
      );
      expect(imported.status.isSuccess, isTrue);
      final opened = await manager.openProject(filePath: imported.value!.projectFilePath);

      expect(opened.status, OcptProjectStatus.ok);
      expect(opened.value!.name, 'Les Vagues');
    });
  });
}
