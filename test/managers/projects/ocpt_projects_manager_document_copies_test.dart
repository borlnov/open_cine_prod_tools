// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The channel `path_provider` answers through.
const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

/// Run the tests of the copies of documents [OcptProjectsManager] removes.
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
    directory = await Directory.systemTemp.createTemp('ocpt_document_copies_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _pathProvider,
      (call) async => directory.path,
    );
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => 'en',
    );
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _pathProvider,
      null,
    );
    await directory.delete(recursive: true);
  });

  Directory copy() => Directory(p.join(directory.path, 'ocpt_document_abc'))..createSync();

  test('what an earlier run left is removed at the start', () async {
    final left = copy();

    await projectsManager.initLifeCycle();

    expect(left.existsSync(), isFalse);
  });

  test('the copies are removed when the project closes', () async {
    await projectsManager.initLifeCycle();
    final created = await projectsManager.createProject(
      name: 'My Movie',
      filePath: p.join(directory.path, 'movie.ocpt'),
    );
    expect(created.status.isSuccess, isTrue);
    final open = copy();

    final closed = await projectsManager.closeCurrentProject();
    expect(closed.isError, isFalse);

    for (var i = 0; i < 100 && open.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(open.existsSync(), isFalse);
  });
}
