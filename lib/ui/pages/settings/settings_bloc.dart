// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_intl/act_intl.dart';
import 'package:act_intl_ui/act_intl_ui.dart';
import 'package:act_themes_manager/act_themes_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_first_weekday.dart';
import 'package:open_cine_prod_tools/ui/pages/settings/settings_event.dart';
import 'package:open_cine_prod_tools/ui/pages/settings/settings_state.dart';

/// This is the bloc class for the settings page.
///
/// It keeps the [OcptSettingsState] in sync with the wanted locale persisted through the
/// [LocalesManager] and the theme/brightness persisted through the [ActThemesManager] (both ACT
/// mixins apply their changes live, app-wide), and carries the app version injected at
/// construction.
class OcptSettingsBloc extends BlocForMixin<OcptSettingsState>
    with
        MixinSetWantedLocaleBloc<OcptSettingsState>,
        MixinActThemesBloc<ActThemesManager, OcptSettingsState>,
        MixinAsyncInitBloc<OcptSettingsState> {
  /// The manager the preferences this page owns are read from and written to.
  final OcptPropertiesManager _propertiesManager;

  /// Create the settings bloc, with an initial state carrying the preferences the [LocalesManager]
  /// and the [ActThemesManager] currently hold, so the page opens on the options actually in use.
  ///
  /// Those managers' streams emit on change and never replay their current value to a new
  /// listener, so neither mixin can push the stored preferences into a freshly built state: a
  /// state starting at "follow the system" would keep claiming so until the user changes
  /// something, and would silently swallow the first pick matching the stored value (choosing
  /// "Dark" while dark is already the persisted preference emits nothing).
  ///
  /// The preferences this app persists itself, [OcptPropertiesManager] being a local-storage
  /// manager rather than an in-memory one, are read asynchronously instead — see
  /// [initAsyncBloc].
  ///
  /// [appVersion] lets tests inject a fixed version instead of resolving
  /// [OcptGlobalManager.packageInfo], whose value is only available once every manager is ready
  /// and, in production, comes from the unmocked `PackageInfo.fromPlatform()` platform channel.
  /// [propertiesManager] is likewise only meant to be overridden by tests.
  factory OcptSettingsBloc({String? appVersion, OcptPropertiesManager? propertiesManager}) {
    final localesManager = globalGetIt().get<LocalesManager>();
    final themesManager = globalGetIt().get<ActThemesManager>();

    return OcptSettingsBloc._(
      OcptSettingsState.init(
        appVersion: appVersion ?? OcptGlobalManager.instance.packageInfo.version,
        currentLocale: localesManager.currentLocale,
        wantedLocale: localesManager.wantedLocale,
        currentTheme: themesManager.currentTheme,
        brightness: themesManager.brightness,
      ),
      propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
    );
  }

  /// Private constructor taking the state the factory seeded from the managers.
  OcptSettingsBloc._(super.initialState, this._propertiesManager);

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptSettingsFirstWeekdayChangedEvent>(_onFirstWeekdayChanged);
    on<OcptSettingsDeviceNameChangedEvent>(_onDeviceNameChanged);
    on<OcptSettingsModeHelpChangedEvent>(_onModeHelpChanged);
  }

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  ///
  /// Reads the preferences [_propertiesManager] holds into the state.
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptSettingsState> emit}) async {
    await super.initAsyncBloc(emit: emit);

    final firstWeekday = await _propertiesManager.firstWeekday.loadOr(OcptFirstWeekday.monday);
    final deviceName = await _propertiesManager.loadDeviceName() ?? '';
    final isModeHelpAutomatic = await _propertiesManager.modeHelpAutomatic.loadOr(true);
    emit(
      state
          .copyWithFirstWeekday(firstWeekday: firstWeekday)
          .copyWithDeviceName(deviceName: deviceName)
          .copyWithModeHelpAutomatic(isAutomatic: isModeHelpAutomatic),
    );
  }

  /// Store the day a week starts on, then show it.
  ///
  /// Nothing has to be told about it: the schedule mode reads the preference on its own load, and
  /// the settings page cannot be open at the same time as a workspace — they are two routes.
  Future<void> _onFirstWeekdayChanged(
    OcptSettingsFirstWeekdayChangedEvent event,
    Emitter<OcptSettingsState> emitter,
  ) async {
    await _propertiesManager.firstWeekday.store(event.firstWeekday);
    emitter(state.copyWithFirstWeekday(firstWeekday: event.firstWeekday));
  }

  /// Store the name of this device, and write it into the project the running sync session keeps
  /// in sync, when there is one.
  Future<void> _onDeviceNameChanged(
    OcptSettingsDeviceNameChangedEvent event,
    Emitter<OcptSettingsState> emitter,
  ) async {
    final managers = AbsGlobalManager.instance?.managers;
    final syncManager = managers != null && managers.isRegistered<OcptSyncManager>()
        ? managers.get<OcptSyncManager>()
        : null;
    if (syncManager == null) {
      await _propertiesManager.storeDeviceName(event.name);
    } else {
      await syncManager.setDeviceName(event.name);
    }

    emitter(state.copyWithDeviceName(deviceName: event.name.trim()));
  }

  /// Store whether the help of a mode opens by itself, then show it.
  ///
  /// Turning it on also forgets the modes whose help this device showed, so that each mode shows
  /// its help again the next time it is opened; turning it off keeps them, so that turning it back
  /// on is what shows everything again.
  Future<void> _onModeHelpChanged(
    OcptSettingsModeHelpChangedEvent event,
    Emitter<OcptSettingsState> emitter,
  ) async {
    await _propertiesManager.modeHelpAutomatic.store(event.isAutomatic);
    if (event.isAutomatic) {
      await _propertiesManager.modeHelpSeenModes.delete();
    }

    emitter(state.copyWithModeHelpAutomatic(isAutomatic: event.isAutomatic));
  }
}
