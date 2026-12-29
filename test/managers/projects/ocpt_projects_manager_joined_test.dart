// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_move_status.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../on_set_photo_test_doubles.dart';

/// Run the tests of what the projects manager does with a project this device joined.
void main() {
  // The properties manager wraps a process-wide singleton, so it is created once and cleared
  // between tests.
  late OcptPropertiesManager properties;
  late Directory tempDir;
  late OcptProjectsManager manager;
  late String projectPath;
  late String outside;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    properties = OcptPropertiesManager();
    await properties.initLifeCycle();
  });

  setUp(() async {
    await properties.deleteAll();
    tempDir = await Directory.systemTemp.createTemp('ocpt_projects_manager_joined_');
    manager = OcptProjectsManager(propertiesManager: properties, appLanguageCode: () => 'en');
    await manager.initLifeCycle();
    projectPath = p.join(tempDir.path, 'project', 'movie.ocpt');
    outside = (File(
      p.join(tempDir.path, 'mine', 'passport.pdf'),
    )..createSync(recursive: true)).path;
    await manager.createProject(name: 'My Movie', filePath: projectPath);
  });

  tearDown(() async {
    await manager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Name [outside] in a document row of the open project, as this device's own.
  Future<void> addAddress() async {
    final database = manager.currentProject!.database;
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'one',
            kind: OcptAssetKind.document,
            path: outside,
            addedAt: DateTime.utc(2026),
          ),
        );
  }

  Future<String> storedPath() async {
    final database = manager.currentProject!.database;

    return (await database.select(database.ocptAssetsTable).getSingle()).path;
  }

  Future<List<String>> missingOfExport() async => [
    for (final asset in (await manager.scanProjectPackageAssets(
      projectFilePath: manager.currentProject!.path,
    ))!.missingAssets)
      asset.assetId,
  ];

  test('a project created here copies what it references', () async {
    await addAddress();

    expect(await missingOfExport(), isEmpty);
    final adopted = await manager.adoptReferencedFiles();

    expect(adopted.value, ['one']);
    expect(ocptIsOwnedAssetPath(await storedPath()), isTrue);
  });

  test('a joined project copies and packages nothing outside its folder, moved too', () async {
    await addAddress();
    await properties.addJoinedProject(path: projectPath, projectId: 'p');

    expect(await missingOfExport(), ['one']);
    expect((await manager.adoptReferencedFiles()).value, isEmpty);

    final newPath = p.join(tempDir.path, 'moved', 'movie.ocpt');
    final moved = await manager.moveCurrentProject(newFilePath: newPath);

    expect(moved.status, OcptProjectMoveStatus.ok);
    expect(await properties.isJoinedProject(path: newPath), isTrue);
    expect(await properties.isJoinedProject(path: projectPath), isFalse);
    expect(await missingOfExport(), ['one']);
    expect((await manager.adoptReferencedFiles()).value, isEmpty);
    expect(await storedPath(), outside);
  });

  test('a photo added to a joined project is copied and shown', () async {
    await properties.addJoinedProject(path: projectPath, projectId: 'p');
    final database = manager.currentProject!.database;
    final personId = (await manager.peopleService.createPerson(database: database)).value!;
    final image = testEncodedPhoto()!;

    final set = await manager.peopleService.setPersonPhoto(
      database: database,
      personId: personId,
      projectFilePath: projectPath,
      image: image,
      label: 'me',
    );
    expect(set.isError, isFalse);
    final people = (await manager.peopleService.loadPeople(
      database: database,
      projectFilePath: projectPath,
    )).value!;

    expect(File(people.single.photo!.localPath).existsSync(), isTrue);
  });

  test('a project created where a joined one stood is not joined', () async {
    expect((await manager.closeCurrentProject()).isError, isFalse);
    final other = p.join(tempDir.path, 'other.ocpt');
    await properties.addJoinedProject(path: other, projectId: 'p');

    await manager.createProject(name: 'Mine', filePath: other);

    expect(await properties.isJoinedProject(path: other), isFalse);
  });

  test('a package imported where a joined project stood is not joined', () async {
    final packagePath = p.join(tempDir.path, 'movie.ocptz');
    await manager.exportProjectPackage(
      projectFilePath: projectPath,
      projectName: 'My Movie',
      packageFilePath: packagePath,
    );
    final parent = Directory(p.join(tempDir.path, 'imports'))..createSync();
    final target = p.join(parent.path, 'My Movie', 'My Movie.ocpt');
    await properties.addJoinedProject(path: target, projectId: 'p');

    final imported = await manager.importProjectPackage(
      packageFilePath: packagePath,
      parentDirectoryPath: parent.path,
    );

    expect(imported.value!.projectFilePath, target);
    expect(await properties.isJoinedProject(path: target), isFalse);
  });

  test('a joined project found elsewhere while shared is remembered there', () async {
    await addAddress();
    final database = manager.currentProject!.database;
    await database
        .into(database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(projectId: 'p', relayBaseUrl: 'https://r.example/'),
        );
    expect((await manager.closeCurrentProject()).isError, isFalse);
    await properties.addJoinedProject(path: '/elsewhere/movie.ocpt', projectId: 'p');

    await manager.openProject(filePath: projectPath);

    expect(await properties.isJoinedProject(path: projectPath), isTrue);
  });

  /// Share the open project under [projectId], as a join left it.
  Future<void> pair(String projectId) async {
    final database = manager.currentProject!.database;
    await database
        .into(database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(
            projectId: projectId,
            relayBaseUrl: 'https://r.example/',
          ),
        );
  }

  /// Close the project, rename its folder as a file manager does, and answer where its file is.
  Future<String> renameByHand() async {
    expect((await manager.closeCurrentProject()).isError, isFalse);
    await Directory(p.dirname(projectPath)).rename(p.join(tempDir.path, 'renamed'));

    return p.join(tempDir.path, 'renamed', 'movie.ocpt');
  }

  test('a joined project unshared then renamed by hand is still joined', () async {
    await addAddress();
    final screenplayId = manager.currentProject!.primaryScreenplayId;
    await properties.addJoinedProject(
      path: projectPath,
      projectId: 'p',
      screenplayIds: [screenplayId],
    );

    final renamed = await renameByHand();
    await manager.openProject(filePath: renamed);

    expect(await properties.isJoinedProject(path: renamed), isTrue);
    expect(await missingOfExport(), ['one']);
    expect((await manager.adoptReferencedFiles()).value, isEmpty);
  });

  test('the package of a project renamed by hand is restricted before it is opened', () async {
    await addAddress();
    await properties.addJoinedProject(
      path: projectPath,
      projectId: 'p',
      screenplayIds: [manager.currentProject!.primaryScreenplayId],
    );

    final renamed = await renameByHand();
    final scanned = await manager.scanProjectPackageAssets(projectFilePath: renamed);

    expect(scanned!.missingAssets.map((asset) => asset.assetId), ['one']);
  });

  for (final (title, isShared) in [('its path', false), ('its relay id', true)]) {
    test('an entry without episodes is filled when the project is found by $title', () async {
      if (isShared) {
        await pair('p');
      }
      final screenplayId = manager.currentProject!.primaryScreenplayId;
      expect((await manager.closeCurrentProject()).isError, isFalse);
      await properties.addJoinedProject(
        path: isShared ? '/elsewhere/movie.ocpt' : projectPath,
        projectId: 'p',
      );

      await manager.openProject(filePath: projectPath);

      expect(await properties.isJoinedProject(path: '/x', screenplayIds: [screenplayId]), isTrue);
    });
  }

  test('another file standing where a joined one was gives it none of its episodes', () async {
    final screenplayId = manager.currentProject!.primaryScreenplayId;
    expect((await manager.closeCurrentProject()).isError, isFalse);
    await properties.addJoinedProject(path: projectPath, projectId: 'p', screenplayIds: ['other']);

    await manager.openProject(filePath: projectPath);

    expect(await properties.isJoinedProject(path: '/x', screenplayIds: [screenplayId]), isFalse);
  });

  /// Name [path] in a document row of the open project, signed by another device.
  Future<void> addForeignAddress(String path) async {
    final database = manager.currentProject!.database;
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'one',
            kind: OcptAssetKind.document,
            path: path,
            addedAt: DateTime.utc(2026),
          ),
        );
    await database
        .into(database.ocptRowFieldVersionsTable)
        .insert(
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'assets',
            rowId: 'one',
            columnName: 'path',
            version: 1,
            deviceId: 'device-b',
          ),
        );
  }

  /// Get the file the only asset of the open project is read at.
  Future<String> shownPath() async {
    final database = manager.currentProject!.database;
    final access = await OcptReferencedFileAccess.load(
      database: database,
      projectFilePath: manager.currentProject!.path,
      deviceId: await properties.loadOrCreateDeviceId(),
      joinedProjects: properties.loadJoinedProjects,
    );

    return access.localPathOf(await database.select(database.ocptAssetsTable).getSingle());
  }

  /// Get the names of the files the package of the open project holds.
  Future<List<String>> packagedNames() async {
    final packagePath = p.join(tempDir.path, 'sent.ocptz');
    final exported = await manager.exportProjectPackage(
      projectFilePath: manager.currentProject!.path,
      projectName: 'My Movie',
      packageFilePath: packagePath,
    );
    expect(exported.status.isSuccess, isTrue);

    return [
      for (final file in ZipDecoder().decodeBytes(File(packagePath).readAsBytesSync()).files)
        p.url.basename(file.name),
    ];
  }

  for (final (title, isJoined) in [
    ('joined project', true),
    ('project created here and shared', false),
  ]) {
    test('a neighbour of a $title is neither shown, copied nor packaged', () async {
      final neighbour = (File(
        p.join(p.dirname(projectPath), 'neighbour.pdf'),
      )..writeAsStringSync('mine')).path;
      await addForeignAddress(neighbour);
      await pair('p');
      if (isJoined) {
        await properties.addJoinedProject(path: projectPath, projectId: 'p');
      }

      expect(await shownPath(), '');
      expect((await manager.adoptReferencedFiles()).value, isEmpty);
      expect(await missingOfExport(), ['one']);
      expect(await packagedNames(), isNot(contains('neighbour.pdf')));
    });
  }

  test('the preview of a version of a joined project follows no address either', () async {
    await addAddress();
    await properties.addJoinedProject(path: projectPath, projectId: 'p');
    final version = await manager.createProjectVersion(name: 'V1', note: '');

    final previewed = await manager.previewVersion(version.value!.id);

    expect(previewed.value!.isReadOnly, isTrue);
    expect(await storedPath(), outside);
    expect(await shownPath(), '');
  });

  test('a referenced file of an imported package is followed, joined or not', () async {
    await addForeignAddress(
      (File(
        p.join(p.dirname(projectPath), 'assets', 'one', 'scan.pdf'),
      )..createSync(recursive: true)).path,
    );
    final packagePath = p.join(tempDir.path, 'movie.ocptz');
    await manager.exportProjectPackage(
      projectFilePath: projectPath,
      projectName: 'My Movie',
      packageFilePath: packagePath,
    );
    final parent = Directory(p.join(tempDir.path, 'imports'))..createSync();

    final imported = await manager.importProjectPackage(
      packageFilePath: packagePath,
      parentDirectoryPath: parent.path,
    );
    final importedPath = imported.value!.projectFilePath;
    await manager.openProject(filePath: importedPath);
    final expected = File(p.join(p.dirname(importedPath), 'assets', 'one', 'scan.pdf'))
        .resolveSymbolicLinksSync();

    expect(await shownPath(), expected);
    await properties.addJoinedProject(path: importedPath, projectId: 'p');
    expect(await shownPath(), expected);
  });

  test('a project never shared follows what another device id of its own wrote', () async {
    // The same person on a new computer, or after losing the settings, is another device id.
    await addForeignAddress(outside);

    expect(await shownPath(), outside);
    expect(await missingOfExport(), isEmpty);
    expect(await packagedNames(), contains('passport.pdf'));

    final version = await manager.createProjectVersion(name: 'V1', note: '');
    final previewed = await manager.previewVersion(version.value!.id);
    expect(previewed.value!.isReadOnly, isTrue);
    expect(await shownPath(), outside);
    expect((await manager.exitPreview()).isError, isFalse);

    expect((await manager.adoptReferencedFiles()).value, ['one']);
    expect(ocptIsOwnedAssetPath(await storedPath()), isTrue);
  });
}
