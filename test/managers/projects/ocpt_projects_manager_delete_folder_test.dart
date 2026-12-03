// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Run the tests of [OcptProjectsManager.deleteProjectFolder].
void main() {
  late OcptPropertiesManager propertiesManager;
  late Directory tempDir;
  late OcptProjectsManager manager;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    tempDir = await Directory.systemTemp.createTemp("ocpt_projects_delete_folder_");
    manager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await manager.initLifeCycle();
  });

  tearDown(() async {
    await manager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  test("deletes the project's folder and forgets it among the recent projects", () async {
    final folder = Directory(p.join(tempDir.path, "Les Vagues"))..createSync();
    final path = p.join(folder.path, "Les Vagues.ocpt");
    File(path).writeAsStringSync("project");
    File(p.join(folder.path, "photo.jpg")).writeAsStringSync("photo");
    await propertiesManager.addRecentProject(
      OcptRecentProjectModel(path: path, name: "Les Vagues", lastOpenedAt: DateTime.now()),
    );

    await manager.deleteProjectFolder(path);

    expect(folder.existsSync(), isFalse);
    expect(await propertiesManager.recentProjects.load(), isEmpty);
    expect(tempDir.existsSync(), isTrue);
  });

  test("a folder already gone is a normal state", () async {
    final path = p.join(tempDir.path, "gone", "gone.ocpt");

    await manager.deleteProjectFolder(path);

    expect(tempDir.existsSync(), isTrue);
  });

  test("closes the project first when it is the open one", () async {
    final folder = Directory(p.join(tempDir.path, "Open One"))..createSync();
    final path = p.join(folder.path, "Open One.ocpt");
    await manager.createProject(name: "Open One", filePath: path);
    expect(manager.currentProject?.path, path);

    await manager.deleteProjectFolder(path);

    expect(manager.currentProject, isNull);
    expect(folder.existsSync(), isFalse);
  });
}
