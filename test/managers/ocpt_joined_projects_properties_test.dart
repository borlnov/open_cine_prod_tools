// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Run the tests of the joined projects the properties manager remembers.
void main() {
  // The properties manager wraps a process-wide singleton, so it is created once and cleared
  // between tests.
  late OcptPropertiesManager properties;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    properties = OcptPropertiesManager();
    await properties.initLifeCycle();
  });

  setUp(() => properties.deleteAll());

  Future<bool> isJoined(String path, [String? projectId]) =>
      properties.isJoinedProject(path: path, projectId: projectId);

  test("a project is joined by its path or by its id", () async {
    expect(await isJoined('/a/movie.ocpt', 'p'), isFalse);

    expect(await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p'), isTrue);

    expect(await isJoined('/a/movie.ocpt'), isTrue);
    expect(await isJoined('/a/../a/movie.ocpt', 'q'), isTrue);
    expect(await isJoined('/b/movie.ocpt', 'p'), isTrue);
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

  test("a stored value that is no list is read as nothing", () async {
    await SharedPreferencesAsyncPlatform.instance!.setString(
      'JOINED_PROJECTS',
      'not json',
      const SharedPreferencesOptions(),
    );

    expect(await isJoined('/a/movie.ocpt', 'p'), isFalse);
    expect(await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p'), isTrue);
  });

  test("a value that cannot be read counts every project as joined, and is kept", () async {
    await SharedPreferencesAsyncPlatform.instance!.setInt(
      'JOINED_PROJECTS',
      1,
      const SharedPreferencesOptions(),
    );

    expect(await isJoined('/a/movie.ocpt', 'p'), isTrue);
    expect(await properties.addJoinedProject(path: '/a/movie.ocpt', projectId: 'p'), isFalse);
    expect(
      await properties.carryJoinedProjectPath(oldPath: '/a/movie.ocpt', newPath: '/b/movie.ocpt'),
      isTrue,
    );
  });
}
