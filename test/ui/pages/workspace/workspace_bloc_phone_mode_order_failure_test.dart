// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Preferences whose string reads and writes fail while [isFailing].
base class _FailingPreferences extends InMemorySharedPreferencesAsync {
  /// Whether every string read and write raises.
  bool isFailing = false;

  /// Class constructor
  _FailingPreferences() : super.empty();

  /// Read a string, or raise.
  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) async {
    _raiseIfFailing();

    return super.getString(key, options);
  }

  /// Write a string, or raise.
  @override
  Future<bool> setString(String key, String value, SharedPreferencesOptions options) async {
    _raiseIfFailing();

    return super.setString(key, value, options);
  }

  /// Raise when [isFailing].
  void _raiseIfFailing() {
    if (isFailing) {
      throw StateError('The preferences cannot be reached');
    }
  }
}

/// What the workspace does with the order of the modes on a phone when the preferences fail.
void main() {
  final preferences = _FailingPreferences();
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = preferences;
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => 'en',
    );
    await projectsManager.initLifeCycle();
  });

  tearDownAll(() => projectsManager.disposeLifeCycle());

  setUp(() => preferences.isFailing = false);

  /// Build a bloc and wait until it is loaded.
  Future<OcptWorkspaceBloc> loadBloc() async {
    final bloc = OcptWorkspaceBloc(
      propertiesManager: propertiesManager,
      projectsManager: projectsManager,
    );
    addTearDown(bloc.close);
    await bloc.stream.firstWhere((state) => !state.isLoading).timeout(const Duration(seconds: 5));

    return bloc;
  }

  test('a failed read opens the workspace on the classic order', () async {
    await propertiesManager.phoneModeOrder.store([OcptWorkspaceMode.budget]);
    preferences.isFailing = true;

    final bloc = await loadBloc();

    expect(bloc.state.phoneModeOrder, ocptClassicPhoneModeOrder);
  });

  test('an order that cannot be written is still shown', () async {
    final bloc = await loadBloc();
    final chosen = ocptPhoneModeOrderOf([OcptWorkspaceMode.resources]);
    preferences.isFailing = true;

    bloc.add(OcptWorkspacePhoneModeOrderChangedEvent(order: chosen));
    await pumpEventQueue(times: 200);

    expect(bloc.state.phoneModeOrder, chosen);
    preferences.isFailing = false;
    expect(await propertiesManager.phoneModeOrder.loadOrNull(), isNot(chosen));
  });
}
