// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_episode_ops.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Preferences whose reads fail while [isFailing], writes still going through.
base class _FailingPreferences extends InMemorySharedPreferencesAsync {
  /// Whether every read raises.
  bool isFailing = false;

  /// Class constructor
  _FailingPreferences() : super.empty();

  /// Read a string, or raise.
  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) {
    _raiseIfFailing();

    return super.getString(key, options);
  }

  /// Read a boolean, or raise.
  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) {
    _raiseIfFailing();

    return super.getBool(key, options);
  }

  /// Raise when [isFailing].
  void _raiseIfFailing() {
    if (isFailing) {
      throw StateError('The preferences cannot be read');
    }
  }
}

/// Run the tests of what [OcptPropertiesManager] does when the preferences cannot be read.
void main() {
  final preferences = _FailingPreferences();
  late OcptPropertiesManager manager;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = preferences;
    manager = OcptPropertiesManager();
    await manager.initLifeCycle();
  });

  setUp(() async {
    preferences.isFailing = false;
    await manager.deleteAll();
  });

  /// Build a recent project at [path].
  OcptRecentProjectModel projectAt(String path) => OcptRecentProjectModel(
    path: path,
    name: path,
    lastOpenedAt: DateTime.utc(2026),
    episodeCount: 1,
  );

  test('a failed read gives no value, or the default', () async {
    await manager.modeHelpAutomatic.store(false);
    preferences.isFailing = true;

    expect(await manager.modeHelpAutomatic.loadOrNull(), isNull);
    expect(await manager.modeHelpAutomatic.loadOr(true), isTrue);
  });

  test('a failed read of the device id writes nothing and keeps one id for the session', () async {
    // A manager of its own: the unsaved id it keeps would leak into the other tests.
    final ownManager = OcptPropertiesManager();
    await ownManager.initLifeCycle();
    await ownManager.deviceId.store('the-stored-id');
    preferences.isFailing = true;

    final first = await ownManager.loadOrCreateDeviceId();
    final second = await ownManager.loadOrCreateDeviceId();
    preferences.isFailing = false;
    final third = await ownManager.loadOrCreateDeviceId();

    expect(first, isNot('the-stored-id'));
    expect(second, first);
    expect(third, first);
    expect(await ownManager.deviceId.loadOrNull(), 'the-stored-id');
  });

  test('a failed read of the recent projects writes nothing', () async {
    await manager.addRecentProject(projectAt('/a'));
    preferences.isFailing = true;

    await manager.addRecentProject(projectAt('/b'));
    await manager.removeRecentProject('/a');
    await manager.updateRecentProjectPath(oldPath: '/a', newPath: '/c');
    await manager.updateRecentProjectName(path: '/a', name: 'renamed');
    await OcptProjectEpisodeOps.recordEpisodeCount(
      path: '/a',
      episodeCount: 9,
      propertiesManager: manager,
    );

    preferences.isFailing = false;
    expect(await manager.recentProjects.loadOrNull(), [projectAt('/a')]);
  });

  test('a damaged recent projects list reads as empty and is healed by the next write', () async {
    await preferences.setString('RECENT_PROJECTS', 'not json', const SharedPreferencesOptions());

    expect(await manager.recentProjects.loadOrNull(), isEmpty);
    await manager.addRecentProject(projectAt('/a'));
    expect(await manager.recentProjects.loadOrNull(), [projectAt('/a')]);
  });

  test('a failed read of the modes whose help was shown writes nothing', () async {
    await manager.addModeHelpSeenMode(OcptWorkspaceMode.onSet);
    preferences.isFailing = true;

    await manager.addModeHelpSeenMode(OcptWorkspaceMode.budget);

    preferences.isFailing = false;
    expect(await manager.modeHelpSeenModes.loadOrNull(), {OcptWorkspaceMode.onSet});
  });

  test('a failed read of the phone mode order gives nothing', () async {
    await manager.phoneModeOrder.store([OcptWorkspaceMode.budget]);
    preferences.isFailing = true;

    expect(await manager.phoneModeOrder.loadOrNull(), isNull);
  });
}
