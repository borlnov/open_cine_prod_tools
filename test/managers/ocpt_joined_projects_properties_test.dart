// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Preferences whose next reads of the joined projects can be made to fail, as a passing error of
/// the system's storage does.
final class _FlakyPreferences extends InMemorySharedPreferencesAsync {
  /// How many reads of the joined projects still fail.
  int failingReads = 0;

  /// Class constructor
  _FlakyPreferences() : super.empty();

  /// Raise while reads are meant to fail.
  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) {
    if (key.endsWith('JOINED_PROJECTS') && failingReads > 0) {
      failingReads--;
      throw PlatformException(code: 'unavailable');
    }

    return super.getString(key, options);
  }
}

/// Run the tests of the joined projects the properties manager remembers.
void main() {
  // The properties manager wraps a process-wide singleton, so it is created once and cleared
  // between tests.
  late OcptPropertiesManager properties;
  final preferences = _FlakyPreferences();

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = preferences;
    properties = OcptPropertiesManager();
    await properties.initLifeCycle();
  });

  setUp(() => properties.deleteAll());

  Future<bool> isJoined(String path, [String? projectId]) =>
      properties.isJoinedProject(path: path, projectId: projectId);

  /// Put [value] where the joined projects are stored.
  Future<void> storeRaw(String value) => SharedPreferencesAsyncPlatform.instance!.setString(
    'JOINED_PROJECTS',
    value,
    const SharedPreferencesOptions(),
  );

  test("a project is joined by its path or by its id", () async {
    expect(await isJoined('/a/movie.ocpt', 'p'), isFalse);

    expect(await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p'), isTrue);

    expect(await isJoined('/a/movie.ocpt'), isTrue);
    expect(await isJoined('/a/../a/movie.ocpt', 'q'), isTrue);
    expect(await isJoined('/b/movie.ocpt', 'p'), isTrue);
    expect(await isJoined('/b/movie.ocpt', 'q'), isFalse);
  });

  test("a project is joined by one of its episodes, which outlive a move and a new path", () async {
    await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p', screenplayIds: ['s1']);
    await properties.forgetJoinedProjectPath('/a/movie.ocpt');

    expect(await isJoined('/b/movie.ocpt', 'q'), isFalse);
    expect(
      await properties.isJoinedProject(path: '/b/x.ocpt', screenplayIds: ['s2', 's1']),
      isTrue,
    );
  });

  test("an entry stored without episodes still reads", () async {
    await storeRaw('[{"path":"/a/movie.ocpt","projectId":"p"}]');

    expect(await isJoined('/a/movie.ocpt'), isTrue);
    expect(await isJoined('/b/movie.ocpt', 'q'), isFalse);
  });

  test("another project taking the path leaves the id joined", () async {
    await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p');

    await properties.forgetJoinedProjectPath('/a/movie.ocpt');

    expect(await isJoined('/a/movie.ocpt', 'q'), isFalse);
    expect(await isJoined('/b/movie.ocpt', 'p'), isTrue);
  });

  test("a move takes the mark along, onto a path that had another", () async {
    await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p');
    await properties.addJoinedProject(path: '/b/movie.ocpt', projectId: 'q');

    await properties.carryJoinedProjectPath(oldPath: '/a/movie.ocpt', newPath: '/b/movie.ocpt');
    expect(await isJoined('/a/movie.ocpt'), isTrue);
    expect(await isJoined('/b/movie.ocpt'), isTrue);

    await properties.updateJoinedProjectPath(oldPath: '/a/movie.ocpt', newPath: '/b/movie.ocpt');
    expect(await isJoined('/a/movie.ocpt'), isFalse);
    expect(await isJoined('/b/movie.ocpt'), isTrue);
    expect((await properties.loadJoinedProjects()).entries.where((e) => e.projectId == 'q'), [
      isA<Object>(),
    ]);
  });

  test("moving a project created here onto a joined one's old path unmarks it", () async {
    await properties.addJoinedProject(path: '/b/movie.ocpt', projectId: 'q');

    await properties.carryJoinedProjectPath(oldPath: '/a/mine.ocpt', newPath: '/b/movie.ocpt');

    expect(await isJoined('/b/movie.ocpt'), isFalse);
  });

  test("writes asked together are all kept", () async {
    await Future.wait([
      for (var i = 0; i < 8; i++) properties.addJoinedProject(path: '/a/$i.ocpt', projectId: 'p$i'),
    ]);

    expect((await properties.loadJoinedProjects()).entries, hasLength(8));
  });

  test("leaving the recent projects does not forget a joined one", () async {
    await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p');
    await properties.addRecentProject(
      OcptRecentProjectModel(path: '/a/movie.ocpt', name: 'M', lastOpenedAt: DateTime.utc(2026)),
    );

    await properties.removeRecentProject('/a/movie.ocpt');

    expect(await isJoined('/a/movie.ocpt'), isTrue);
  });

  for (final (title, value) in [
    ('text that is not JSON', 'not json'),
    ('something else than a list', '{}'),
    ('a bad entry', '[{"path":"/c/movie.ocpt","projectId":"r"},{"path":1}]'),
  ]) {
    test("a stored $title counts every project as joined, after a write too", () async {
      await storeRaw(value);

      expect(await isJoined('/a/movie.ocpt', 'p'), isTrue);
      expect(await properties.forgetJoinedProjectPath('/a/movie.ocpt'), isTrue);
      expect(await isJoined('/a/movie.ocpt', 'p'), isTrue);
      expect(await properties.addJoinedProject(path: '/b/movie.ocpt', projectId: 'q'), isTrue);
      expect(await isJoined('/a/movie.ocpt', 'p'), isTrue);
      expect(
        (await properties.loadJoinedProjects()).entries.map((e) => e.projectId),
        contains('q'),
      );
    });
  }

  test("a read that fails once is made again, and nothing of the list is lost", () async {
    await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p');
    preferences.failingReads = 1;

    expect(await properties.addJoinedProject(path: '/b/movie.ocpt', projectId: 'q'), isTrue);

    final stored = await properties.loadJoinedProjects();
    expect(stored.isEveryProjectJoined, isFalse);
    expect(stored.entries.map((entry) => entry.projectId), ['p', 'q']);
  });

  test("a read that keeps failing writes nothing, and counts every project joined", () async {
    await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p');
    preferences.failingReads = 2;

    expect(await properties.addJoinedProject(path: '/b/movie.ocpt', projectId: 'q'), isFalse);

    final stored = await properties.loadJoinedProjects();
    expect(stored.isEveryProjectJoined, isFalse);
    expect(stored.entries.map((entry) => entry.projectId), ['p']);
    preferences.failingReads = 2;
    expect(await isJoined('/z/movie.ocpt', 'z'), isTrue);
  });

  test("a write that changes nothing writes nothing", () async {
    await storeRaw('[ ]');

    expect(
      await properties.carryJoinedProjectPath(oldPath: '/a/mine.ocpt', newPath: '/b/mine.ocpt'),
      isTrue,
    );
    expect(await properties.forgetJoinedProjectPath('/a/mine.ocpt'), isTrue);

    expect(
      await SharedPreferencesAsyncPlatform.instance!.getString(
        'JOINED_PROJECTS',
        const SharedPreferencesOptions(),
      ),
      '[ ]',
    );
  });
}
