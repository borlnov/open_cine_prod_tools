// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The channel `path_provider` answers through.
const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

/// Run the tests of the files of erased people [OcptProjectsManager] removes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ocpt_erased_manager_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _pathProvider,
      (call) async => directory.path,
    );
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => 'en',
    );
    await projectsManager.initLifeCycle();
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _pathProvider,
      null,
    );
    await directory.delete(recursive: true);
  });

  String projectPath() => p.join(directory.path, 'movie.ocpt');

  File photo() => File(p.join(directory.path, 'assets', 'a', '0123456789abcdef.jpg'));

  Directory openedCopy() => Directory(p.join(directory.path, 'ocpt_document_abc'))..createSync();

  Future<void> writePhoto() async {
    await photo().parent.create(recursive: true);
    await photo().writeAsString('a photo');
  }

  /// Leave the project as an erasure received from another device does, the file still there.
  Future<void> erase() async {
    final database = projectsManager.currentProject!.fileDatabase;
    await database
        .into(database.ocptPeopleTable)
        .insert(OcptPeopleTableCompanion.insert(id: 'ada', isDeleted: const Value(true)));
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'a',
            kind: OcptAssetKind.personPhoto,
            path: '',
            addedAt: DateTime(2026),
            isDeleted: const Value(true),
            personId: const Value('ada'),
          ),
        );
    await database
        .into(database.ocptPersonErasuresTable)
        .insert(OcptPersonErasuresTableCompanion.insert(personId: 'ada', erasedAt: DateTime(2026)));
  }

  Future<void> create() async {
    final created = await projectsManager.createProject(name: 'Movie', filePath: projectPath());
    expect(created.status.isSuccess, isTrue);
  }

  test('opening a project removes the files of the people erased, and the copies', () async {
    await create();
    await erase();
    expect((await projectsManager.closeCurrentProject()).isError, isFalse);
    await writePhoto();
    final copy = openedCopy();

    final opened = await projectsManager.openProject(filePath: projectPath());

    expect(opened.status.isSuccess, isTrue);
    expect(photo().existsSync(), isFalse);
    expect(copy.existsSync(), isFalse);
  });

  test('a sweep with nothing to remove leaves the copies of the documents', () async {
    await create();
    final copy = openedCopy();

    expect((await projectsManager.sweepErasedFiles()).isError, isFalse);

    expect(copy.existsSync(), isTrue);
  });

  test('restoring a version removes the files of the people erased', () async {
    await create();
    final version = await projectsManager.createProjectVersion(name: 'v1', note: '');
    await erase();
    await writePhoto();

    final status = await projectsManager.restoreProjectVersion(
      versionId: version.value!.id,
      safetyVersionName: 'before',
    );

    expect(status.isSuccess, isTrue);
    expect(photo().existsSync(), isFalse);
  });
}
