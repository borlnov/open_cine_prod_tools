// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_dialog_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_dialog_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_dialog_state.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Run the tests of [OcptModeHelpDialogBloc]: what an open dialog of a help leaves behind.
void main() {
  late OcptPropertiesManager properties;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    properties = OcptPropertiesManager();
    await properties.initLifeCycle();
  });

  setUp(() async {
    await properties.deleteAll();
  });

  /// Build the bloc of a dialog of the help of the on-set mode over the in-memory preferences.
  OcptModeHelpDialogBloc build({bool isAutomatic = true}) {
    final bloc = OcptModeHelpDialogBloc(
      mode: OcptWorkspaceMode.onSet,
      isAutomatic: isAutomatic,
      propertiesManager: properties,
    );
    addTearDown(bloc.close);

    return bloc;
  }

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<OcptModeHelpDialogState> waitFor(
    OcptModeHelpDialogBloc bloc,
    bool Function(OcptModeHelpDialogState) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  test('starts on the preference the dialog opened on, with nothing written', () {
    final bloc = build(isAutomatic: false);

    expect(bloc.state.isAutomatic, isFalse);
    expect(bloc.state.isSettled, isFalse);
  });

  test('closing the dialog marks the mode as seen, and keeps the modes already seen', () async {
    await properties.modeHelpSeenModes.store({OcptWorkspaceMode.budget});
    final bloc = build()..add(const OcptModeHelpDialogClosedEvent());

    await waitFor(bloc, (state) => state.isSettled);

    expect(await properties.modeHelpSeenModes.loadOrNull(), {
      OcptWorkspaceMode.budget,
      OcptWorkspaceMode.onSet,
    });
  });

  test('turning the automatic help off is stored for every mode', () async {
    final bloc = build()..add(const OcptModeHelpDialogAutomaticChangedEvent(isAutomatic: false));

    final state = await waitFor(bloc, (state) => !state.isAutomatic);

    expect(state.isAutomatic, isFalse);
    expect(await properties.modeHelpAutomatic.loadOrNull(), isFalse);
  });

  test('turning it back on is stored too, without touching the modes seen', () async {
    await properties.modeHelpAutomatic.store(false);
    await properties.modeHelpSeenModes.store({OcptWorkspaceMode.onSet});
    final bloc = build(isAutomatic: false)
      ..add(const OcptModeHelpDialogAutomaticChangedEvent(isAutomatic: true));

    await waitFor(bloc, (state) => state.isAutomatic);

    expect(await properties.modeHelpAutomatic.loadOrNull(), isTrue);
    expect(await properties.modeHelpSeenModes.loadOrNull(), {OcptWorkspaceMode.onSet});
  });
}
