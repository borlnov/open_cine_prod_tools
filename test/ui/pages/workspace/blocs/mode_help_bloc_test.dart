// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_mode_help_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_state.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Run the tests of [OcptModeHelpBloc]: when the help of a mode opens by itself or is asked for.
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

  /// Build the bloc of [mode] over the in-memory preferences.
  OcptModeHelpBloc build([OcptWorkspaceMode mode = OcptWorkspaceMode.onSet]) {
    final bloc = OcptModeHelpBloc(mode: mode, propertiesManager: properties);
    addTearDown(bloc.close);

    return bloc;
  }

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<OcptModeHelpState> waitFor(
    OcptModeHelpBloc bloc,
    bool Function(OcptModeHelpState) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  test('nothing is requested before the mode asked for anything', () {
    final bloc = build();

    expect(bloc.state.request, isNull);
    expect(bloc.state.hasEvaluated, isFalse);
  });

  test('a mode never seen opens its help by itself on the first opening', () async {
    final bloc = build()..add(const OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: true));

    final state = await waitFor(bloc, (state) => state.request != null);

    expect(state.request, OcptModeHelpCause.automatic);
    expect(state.isAutomatic, isTrue);
    expect(state.hasEvaluated, isTrue);
  });

  test('the opening is decided once: a second evaluation asks for nothing', () async {
    final bloc = build()..add(const OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: true));
    await waitFor(bloc, (state) => state.request != null);
    bloc.add(const OcptModeHelpRequestHandledEvent());
    await waitFor(bloc, (state) => state.request == null);

    bloc.add(const OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: true));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(bloc.state.request, isNull);
  });

  test('a mode already seen does not open its help by itself', () async {
    await properties.modeHelpSeenModes.store({OcptWorkspaceMode.onSet});
    final bloc = build()..add(const OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: true));

    await waitFor(bloc, (state) => state.hasEvaluated);

    expect(bloc.state.request, isNull);
  });

  test('another mode seen leaves this one to open', () async {
    await properties.modeHelpSeenModes.store({OcptWorkspaceMode.budget});
    final bloc = build()..add(const OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: true));

    final state = await waitFor(bloc, (state) => state.request != null);

    expect(state.request, OcptModeHelpCause.automatic);
  });

  test('with the automatic help turned off nothing opens by itself', () async {
    await properties.modeHelpAutomatic.store(false);
    final bloc = build()..add(const OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: true));

    final state = await waitFor(bloc, (state) => state.hasEvaluated);

    expect(state.request, isNull);
    expect(state.isAutomatic, isFalse);
  });

  test(
    'a mode that cannot open now (preview, a sheet, no day) opens nothing and is not seen',
    () async {
      final bloc = build()
        ..add(const OcptModeHelpOpeningEvaluatedEvent(canOpenAutomatically: false));

      await waitFor(bloc, (state) => state.hasEvaluated);

      expect(bloc.state.request, isNull);
      expect(await properties.modeHelpSeenModes.loadOrNull(), isNull);
    },
  );

  test('a manual request opens the help whatever the preference says', () async {
    await properties.modeHelpAutomatic.store(false);
    await properties.modeHelpSeenModes.store({OcptWorkspaceMode.onSet});
    final bloc = build()..add(const OcptModeHelpRequestedEvent());

    final state = await waitFor(bloc, (state) => state.request != null);

    expect(state.request, OcptModeHelpCause.manual);
    expect(state.isAutomatic, isFalse);
  });

  test('the request is cleared once the host handled it', () async {
    final bloc = build()..add(const OcptModeHelpRequestedEvent());
    await waitFor(bloc, (state) => state.request != null);

    bloc.add(const OcptModeHelpRequestHandledEvent());

    await waitFor(bloc, (state) => state.request == null);
  });
}
