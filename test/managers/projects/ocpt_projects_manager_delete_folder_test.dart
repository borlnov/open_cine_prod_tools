// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart';

/// Run the tests of [OcptProjectsManager.deleteProjectCopy].
void main() {
  late OcptPropertiesManager propertiesManager;
  late Directory tempDir;
  late OcptProjectsManager manager;

  /// Build and start the manager under test, standing for a phone when [isMobile], whose
  /// app folder is [directory], or the test's own.
  Future<void> startManager({required bool isMobile, Directory? directory}) async {
    await manager.disposeLifeCycle();
    manager = _TestProjectsManager(
      directory: directory ?? tempDir,
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
      platformManager: _StubPlatformManager(isMobile: isMobile),
    );
    await manager.initLifeCycle();
  }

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
      platformManager: _StubPlatformManager(isMobile: false),
    );
    await manager.initLifeCycle();
  });

  tearDown(() async {
    await manager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  test(
    "on a phone, deletes the project's folder and forgets it among the recent projects",
    () async {
      await startManager(isMobile: true);
      final folder = Directory(p.join(tempDir.path, "Les Vagues"))..createSync();
      final path = p.join(folder.path, "Les Vagues.ocpt");
      File(path).writeAsStringSync("project");
      File(p.join(folder.path, "photo.jpg")).writeAsStringSync("photo");
      await propertiesManager.addRecentProject(
        OcptRecentProjectModel(path: path, name: "Les Vagues", lastOpenedAt: DateTime.now()),
      );

      await manager.deleteProjectCopy(path);

      expect(folder.existsSync(), isFalse);
      expect(await propertiesManager.recentProjects.loadOrNull(), isEmpty);
      expect(tempDir.existsSync(), isTrue);
    },
  );

  test("on a phone, a project lying beside the others takes none of them with it", () async {
    await startManager(isMobile: true);
    final path = p.join(tempDir.path, "Les Vagues.ocpt");
    File(path).writeAsStringSync("project");
    final other = File(p.join(tempDir.path, "Autre.ocpt"))..writeAsStringSync("other");

    await manager.deleteProjectCopy(path);

    expect(File(path).existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
  });

  test("on a phone, a project lying beside the others takes its own photos with it", () async {
    await startManager(isMobile: true);
    final path = p.join(tempDir.path, "Les Vagues.ocpt");
    sqlite3.open(path)
      ..execute("CREATE TABLE assets (id TEXT, path TEXT NOT NULL)")
      ..execute(
        "INSERT INTO assets (id, path) VALUES "
        "('1', 'assets/mine/a.jpg'), ('2', 'photo.jpg'), ('3', 'assets/../b.jpg'), "
        "('4', 'assets/c.jpg')",
      )
      ..dispose();
    final mine = File(p.join(tempDir.path, "assets", "mine", "a.jpg"))..createSync(recursive: true);
    final other = File(p.join(tempDir.path, "assets", "other", "a.jpg"))
      ..createSync(recursive: true);

    await manager.deleteProjectCopy(path);

    expect(File(path).existsSync(), isFalse);
    expect(mine.parent.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
  });

  test("on a phone, the app's own folder stays once its last project is gone", () async {
    final appFolder = Directory(p.join(tempDir.path, "app"))..createSync();
    await startManager(isMobile: true, directory: appFolder);
    final path = p.join(appFolder.path, "Seul.ocpt");
    File(path).writeAsStringSync("project");

    await manager.deleteProjectCopy(path);

    expect(File(path).existsSync(), isFalse);
    expect(appFolder.existsSync(), isTrue);
  });

  test("on a desktop, deletes the project files and keeps the person's own", () async {
    final folder = Directory(p.join(tempDir.path, "Les Vagues"))..createSync();
    final path = p.join(folder.path, "Les Vagues.ocpt");
    File(path).writeAsStringSync("project");
    File("$path-wal").writeAsStringSync("wal");
    File("$path-shm").writeAsStringSync("shm");
    final photo = File(p.join(folder.path, "photo.jpg"))..writeAsStringSync("photo");
    await propertiesManager.addRecentProject(
      OcptRecentProjectModel(path: path, name: "Les Vagues", lastOpenedAt: DateTime.now()),
    );

    await manager.deleteProjectCopy(path);

    expect(File(path).existsSync(), isFalse);
    expect(File("$path-wal").existsSync(), isFalse);
    expect(File("$path-shm").existsSync(), isFalse);
    expect(photo.existsSync(), isTrue);
    expect(await propertiesManager.recentProjects.loadOrNull(), isEmpty);
  });

  test("on a desktop, a folder left empty goes too", () async {
    final folder = Directory(p.join(tempDir.path, "Seul"))..createSync();
    final path = p.join(folder.path, "Seul.ocpt");
    File(path).writeAsStringSync("project");

    await manager.deleteProjectCopy(path);

    expect(folder.existsSync(), isFalse);
    expect(tempDir.existsSync(), isTrue);
  });

  test("a folder already gone is a normal state", () async {
    final path = p.join(tempDir.path, "gone", "gone.ocpt");

    await manager.deleteProjectCopy(path);

    expect(tempDir.existsSync(), isTrue);
  });

  test("closes the project first when it is the open one", () async {
    final folder = Directory(p.join(tempDir.path, "Open One"))..createSync();
    final path = p.join(folder.path, "Open One.ocpt");
    await manager.createProject(name: "Open One", filePath: path);
    expect(manager.currentProject?.path, path);

    await manager.deleteProjectCopy(path);

    expect(manager.currentProject, isNull);
    expect(folder.existsSync(), isFalse);
  });
}

/// A [PlatformManager] whose [isMobile] is stubbed, so both sides of the deletion can be exercised.
class _StubPlatformManager extends PlatformManager {
  /// Whether this double stands for a mobile platform.
  @override
  final bool isMobile;

  /// Class constructor
  _StubPlatformManager({required this.isMobile});
}

/// A projects manager whose [newProjectsDirectory] is the [directory] the test gave, since asking
/// the platform for its own needs the plugins a plain test run does not register.
class _TestProjectsManager extends OcptProjectsManager {
  /// The folder standing for the app's own documents directory.
  final Directory directory;

  /// Class constructor
  _TestProjectsManager({
    required this.directory,
    super.propertiesManager,
    super.appLanguageCode,
    super.platformManager,
  });

  /// Answer with the directory the test gave.
  @override
  Future<Directory> newProjectsDirectory() async => directory;
}
