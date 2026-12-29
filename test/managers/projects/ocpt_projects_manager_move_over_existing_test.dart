// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_move_status.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// A file whose copy fails once part of the destination is written.
class _HalfCopiedFile implements File {
  /// Write the start of the destination, then fail.
  @override
  Future<File> copy(String newPath) async {
    await Zone.root.run(() => File(newPath).writeAsString("ima"));
    throw const FileSystemException("The disk is full");
  }

  /// Refuse anything else than a copy.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Run the tests of a project move towards a place that already holds files.
void main() {
  // The properties manager wraps a process-wide singleton, so it is created once and cleared
  // between tests.
  late OcptPropertiesManager propertiesManager;

  late Directory tempDir;

  late OcptProjectsManager manager;

  late String oldPath;
  late String destination;
  late String newPath;

  setUpAll(() async {
    // The manager logs through appLogger(), which requires a global manager instance to be set.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    tempDir = await Directory.systemTemp.createTemp("ocpt_projects_manager_move_test_");
    manager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await manager.initLifeCycle();
    oldPath = p.join(tempDir.path, "movie.ocpt");
    destination = p.join(tempDir.path, "moved");
    newPath = p.join(destination, "movie.ocpt");
    await manager.createProject(name: "My Movie", filePath: oldPath);
  });

  tearDown(() async {
    await manager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// The file at [path] under the folder the project starts in, holding [content].
  File writeFile(String path, String content) => File(p.join(tempDir.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  /// Adds a row naming the owned image of the asset [id], and writes that image beside the
  /// project, holding [content].
  Future<void> addPhoto(String id, {String content = "image"}) async {
    writeFile("assets/$id/abc.jpg", content);
    final database = manager.currentProject!.database;
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: id,
            kind: OcptAssetKind.onSetPhoto,
            path: "assets/$id/abc.jpg",
            addedAt: DateTime.utc(2026, 2, 2),
          ),
        );
  }

  /// Checks that a failed move left the original project and its photos where they were.
  void expectTheOriginalIntact() {
    expect(manager.currentProject?.path, oldPath);
    expect(File(oldPath).existsSync(), isTrue);
    expect(File(newPath).existsSync(), isFalse);
    expect(File(p.join(tempDir.path, "assets", "photo-1", "abc.jpg")).existsSync(), isTrue);
  }

  test("takes back the files it copied, and keeps what was already there", () async {
    await addPhoto("photo-1");
    await addPhoto("photo-2");
    final theirs = writeFile("moved/assets/photo-1/theirs.jpg", "theirs");
    // A file where the second photo's folder goes makes the copy fail after the first one.
    final blocker = writeFile("moved/assets/photo-2", "blocker");

    final result = await manager.moveCurrentProject(newFilePath: newPath);

    expect(result.status, OcptProjectMoveStatus.ioError);
    expectTheOriginalIntact();
    expect(theirs.readAsStringSync(), "theirs");
    expect(blocker.readAsStringSync(), "blocker");
    expect(File(p.join(destination, "assets", "photo-1", "abc.jpg")).existsSync(), isFalse);
  });

  test("leaves an identical file as it is when the move succeeds", () async {
    await addPhoto("photo-1");
    final there = writeFile("moved/assets/photo-1/abc.jpg", "image")
      ..setLastModifiedSync(DateTime.utc(2020));

    final result = await manager.moveCurrentProject(newFilePath: newPath);

    expect(result.status, OcptProjectMoveStatus.ok);
    expect(there.readAsStringSync(), "image");
    expect(there.lastModifiedSync().toUtc(), DateTime.utc(2020));
  });

  test("keeps an identical file that was already there when the move fails", () async {
    await addPhoto("photo-1");
    await addPhoto("photo-2");
    final there = writeFile("moved/assets/photo-1/abc.jpg", "image");
    writeFile("moved/assets/photo-2", "blocker");

    final result = await manager.moveCurrentProject(newFilePath: newPath);

    expect(result.status, OcptProjectMoveStatus.ioError);
    expectTheOriginalIntact();
    expect(there.readAsStringSync(), "image");
  });

  for (final (label, content) in [("of the same size", "imagf"), ("longer", "other image")]) {
    test("refuses to replace a different file $label", () async {
      await addPhoto("photo-1");
      final there = writeFile("moved/assets/photo-1/abc.jpg", content);

      final result = await manager.moveCurrentProject(newFilePath: newPath);

      expect(result.status, OcptProjectMoveStatus.ioError);
      expectTheOriginalIntact();
      expect(there.readAsStringSync(), content);
    });
  }

  test("takes back the empty folders it created", () async {
    await addPhoto("photo-1");
    await addPhoto("photo-2");
    // A source file nobody may read makes the copy fail once folders have been created.
    final unreadable = p.join(tempDir.path, "assets", "photo-2", "abc.jpg");
    Process.runSync("chmod", ["000", unreadable]);
    addTearDown(() => Process.runSync("chmod", ["600", unreadable]));

    final result = await manager.moveCurrentProject(
      newFilePath: p.join(destination, "deeper", "movie.ocpt"),
    );

    expect(result.status, OcptProjectMoveStatus.ioError);
    expect(Directory(destination).existsSync(), isFalse);
  }, skip: Platform.isWindows ? "needs POSIX permissions" : false);

  test("takes back the parent folders of a file it could not write", () async {
    final result = await manager.moveCurrentProject(
      // A name no file system takes, so the folders are made and the copy is not.
      newFilePath: p.join(destination, "deeper", "${"a" * 300}.ocpt"),
    );

    expect(result.status, OcptProjectMoveStatus.ioError);
    expect(Directory(destination).existsSync(), isFalse);
  });

  /// The image of the asset [id] beside the project file in [folder].
  File photoIn(String folder, [String id = "photo-1"]) =>
      File(p.join(folder, "assets", id, "abc.jpg"));

  for (final linked in ["", "assets", p.join("assets", "photo-1")]) {
    test("keeps the photos of a destination linked at '$linked'", () async {
      await addPhoto("photo-1");
      final link = p.join(destination, linked);
      Directory(p.dirname(link)).createSync(recursive: true);
      Link(link).createSync(p.join(tempDir.path, linked));
      // Another name, since a linked project folder already holds the old one.
      final target = p.join(destination, "movie2.ocpt");

      final result = await manager.moveCurrentProject(newFilePath: target);

      expect(result.status, OcptProjectMoveStatus.ok);
      expect(photoIn(tempDir.path).readAsStringSync(), "image");
      expect(photoIn(destination).readAsStringSync(), "image");
    }, skip: Platform.isWindows ? "needs symbolic links" : false);
  }

  test("keeps what a linked source folder leads to", () async {
    await addPhoto("photo-1");
    final store = Directory(p.join(tempDir.path, "store"));
    Directory(p.join(tempDir.path, "assets", "photo-1")).renameSync(store.path);
    Link(p.join(tempDir.path, "assets", "photo-1")).createSync(store.path);

    final result = await manager.moveCurrentProject(newFilePath: newPath);

    expect(result.status, OcptProjectMoveStatus.ok);
    expect(photoIn(destination).readAsStringSync(), "image");
    expect(File(p.join(store.path, "abc.jpg")).readAsStringSync(), "image");
  }, skip: Platform.isWindows ? "needs symbolic links" : false);

  test("keeps a link inside an asset folder", () async {
    await addPhoto("photo-1");
    final elsewhere = writeFile("elsewhere.jpg", "elsewhere");
    final link = Link(p.join(tempDir.path, "assets", "photo-1", "linked.jpg"))
      ..createSync(elsewhere.path);

    final result = await manager.moveCurrentProject(newFilePath: newPath);

    expect(result.status, OcptProjectMoveStatus.ok);
    expect(link.existsSync(), isTrue);
    expect(elsewhere.readAsStringSync(), "elsewhere");
    expect(photoIn(tempDir.path).existsSync(), isFalse);
  }, skip: Platform.isWindows ? "needs symbolic links" : false);

  test("keeps a project moved inside one of its own asset folders", () async {
    await addPhoto("photo-1");
    final inside = p.join(tempDir.path, "assets", "photo-1", "sub");
    final target = p.join(inside, "movie.ocpt");

    final result = await manager.moveCurrentProject(newFilePath: target);

    expect(result.status, OcptProjectMoveStatus.ok);
    expect(File(target).existsSync(), isTrue);
    expect(photoIn(inside).readAsStringSync(), "image");
    expect(File(p.join(inside, "assets", "photo-1", "movie.ocpt")).existsSync(), isFalse);
    expect(photoIn(tempDir.path).existsSync(), isFalse);
  });

  test("keeps a project moved inside an asset folder through a link", () async {
    await addPhoto("photo-1");
    final inside = Directory(p.join(tempDir.path, "assets", "photo-1", "sub"))..createSync();
    Link(destination).createSync(inside.path);

    final result = await manager.moveCurrentProject(newFilePath: newPath);

    expect(result.status, OcptProjectMoveStatus.ok);
    expect(File(newPath).existsSync(), isTrue);
    expect(photoIn(destination).readAsStringSync(), "image");
  }, skip: Platform.isWindows ? "needs symbolic links" : false);

  test("takes back a file it could only write in part", () async {
    await addPhoto("photo-1");
    final source = photoIn(tempDir.path).path;

    final result = await IOOverrides.runZoned(
      () => manager.moveCurrentProject(newFilePath: newPath),
      createFile: (path) => path == source ? _HalfCopiedFile() : Zone.root.run(() => File(path)),
    );

    expect(result.status, OcptProjectMoveStatus.ioError);
    expectTheOriginalIntact();
    expect(Directory(destination).existsSync(), isFalse);
  });

  for (final suffix in ["", "-wal", "-shm"]) {
    test("refuses to move a relay sidecar over a '.relay.sqlite$suffix'", () async {
      final sidecar = writeFile("movie.relay.sqlite", "mine");
      final there = writeFile("moved/movie.relay.sqlite$suffix", "theirs");

      final result = await manager.moveCurrentProject(newFilePath: newPath);

      expect(result.status, OcptProjectMoveStatus.fileAlreadyExists);
      expect(manager.currentProject?.path, oldPath);
      expect(File(newPath).existsSync(), isFalse);
      expect(sidecar.readAsStringSync(), "mine");
      expect(there.readAsStringSync(), "theirs");
    });
  }

  test("renames a project without taking its own relay sidecar for another's", () async {
    final sidecar = writeFile("movie.relay.sqlite", "mine");

    final result = await manager.moveCurrentProject(
      newFilePath: p.join(tempDir.path, "movie.copy"),
    );

    expect(result.status, OcptProjectMoveStatus.ok);
    expect(sidecar.readAsStringSync(), "mine");
  });

  test("never takes back a folder that was already there", () async {
    final there = Directory(p.join(destination, "assets", "photo-1"))..createSync(recursive: true);
    await addPhoto("photo-1");
    await addPhoto("photo-2");
    writeFile("moved/assets/photo-2", "blocker");

    final result = await manager.moveCurrentProject(newFilePath: newPath);

    expect(result.status, OcptProjectMoveStatus.ioError);
    expect(there.existsSync(), isTrue);
    expect(there.listSync(), isEmpty);
  });
}
