// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_join_attempt.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Run the tests of what a failed join takes back.
void main() {
  // The properties manager wraps a process-wide singleton, so it is created once and cleared
  // between tests.
  late OcptPropertiesManager properties;
  late Directory tempDir;
  late String folder;
  late String projectPath;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    properties = OcptPropertiesManager();
    await properties.initLifeCycle();
  });

  setUp(() async {
    await properties.deleteAll();
    tempDir = await Directory.systemTemp.createTemp('ocpt_sync_join_attempt_');
    folder = p.join(tempDir.path, 'Movie');
    projectPath = p.join(folder, 'Movie.ocpt');
  });

  tearDown(() => tempDir.delete(recursive: true));

  /// Claim [projectPath], then write the files a join unpacks there.
  Future<OcptSyncJoinAttempt> unpack() async {
    final attempt = OcptSyncJoinAttempt(
      propertiesManager: properties,
      logger: const SilentLogger(),
    );
    await attempt.claim(path: projectPath, projectId: 'p');
    for (final path in [projectPath, p.join(folder, 'assets', 'one', 'a.pdf')]) {
      File(path)
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      attempt.writtenPaths.add(path);
    }

    return attempt;
  }

  Future<bool> isMarked() => properties.isJoinedProject(path: projectPath);

  test('takes back the files, the folder it made and the mark', () async {
    final attempt = await unpack();
    File('$projectPath-wal').writeAsStringSync('x');

    await attempt.undo();

    expect(Directory(folder).existsSync(), isFalse);
    expect(await isMarked(), isFalse);
  });

  test('keeps the mark of a project file that cannot be deleted', () async {
    final attempt = await unpack();
    await Process.run('chmod', ['u-w', folder]);
    addTearDown(() => Process.run('chmod', ['u+w', folder]));

    await attempt.undo();

    expect(File(projectPath).existsSync(), isTrue);
    expect(await isMarked(), isTrue);
  }, skip: Platform.isWindows);

  test('leaves what was in a reused folder, before or since', () async {
    Directory(folder).createSync();
    final system = File(p.join(folder, '.DS_Store'))..writeAsStringSync('x');
    final attempt = await unpack();
    final added = File(p.join(folder, 'assets', 'notes.txt'))..writeAsStringSync('mine');

    await attempt.undo();

    expect(system.existsSync(), isTrue);
    expect(added.existsSync(), isTrue);
    expect(File(projectPath).existsSync(), isFalse);
    expect(await isMarked(), isFalse);
  });

  test('deletes nothing when nothing was unpacked', () async {
    Directory(folder).createSync();
    final attempt = OcptSyncJoinAttempt(
      propertiesManager: properties,
      logger: const SilentLogger(),
    );
    await attempt.claim(path: projectPath, projectId: 'p');
    final added = File('$projectPath-wal')..writeAsStringSync('mine');

    await attempt.undo();

    expect(added.existsSync(), isTrue);
    expect(await isMarked(), isFalse);
  });
}
