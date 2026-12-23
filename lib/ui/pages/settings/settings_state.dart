// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui' show Brightness, Locale;

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_intl_ui/act_intl_ui.dart';
import 'package:act_themes_manager/act_themes_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_first_weekday.dart';

/// The state of the settings page bloc.
///
/// Carries the current/wanted locale and the current theme/brightness (both applied live,
/// app-wide, through [MixinSetWantedLocaleState] and [MixinActThemesState]), the calendar
/// preferences this app persists itself, plus the injected app version shown in the about
/// section.
class OcptSettingsState extends BlocStateForMixin<OcptSettingsState>
    with MixinSetWantedLocaleState<OcptSettingsState>, MixinActThemesState<OcptSettingsState> {
  /// {@macro act_intl_ui.MixinSetWantedLocaleState.currentLocale}
  @override
  final Locale currentLocale;

  /// {@macro act_intl_ui.MixinSetWantedLocaleState.wantedLocale}
  @override
  final Locale? wantedLocale;

  /// {@macro act_themes_manager.MixinActThemesState.currentTheme}
  @override
  final MixinActThemes currentTheme;

  /// {@macro act_themes_manager.MixinActThemesState.brightness}
  @override
  final Brightness? brightness;

  /// The application version shown in the about section, injected at bloc creation.
  final String appVersion;

  /// The app-wide day a week starts on, as last read from `OcptPropertiesManager.firstWeekday`.
  /// Starts at [OcptFirstWeekday.monday] until that asynchronous read lands.
  final OcptFirstWeekday firstWeekday;

  /// The name this person gave this device for syncing, or the empty string when they gave none.
  final String deviceName;

  /// Whether the help of a mode opens by itself the first time the mode is opened on this device,
  /// as last read from `OcptPropertiesManager.modeHelpAutomatic`. Starts at true until that
  /// asynchronous read lands.
  final bool isModeHelpAutomatic;

  /// Class constructor
  const OcptSettingsState({
    required this.currentLocale,
    required this.wantedLocale,
    required this.currentTheme,
    required this.brightness,
    required this.appVersion,
    required this.firstWeekday,
    required this.deviceName,
    required this.isModeHelpAutomatic,
  });

  /// Init class constructor, taking the preferences the managers hold when the bloc is created.
  const OcptSettingsState.init({
    required this.currentLocale,
    required this.wantedLocale,
    required this.currentTheme,
    required this.brightness,
    required this.appVersion,
  }) : firstWeekday = OcptFirstWeekday.monday,
       deviceName = '',
       isModeHelpAutomatic = true;

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  @override
  OcptSettingsState copyWith({
    Locale? currentLocale,
    Locale? wantedLocale,
    bool forceWantedLocaleValue = false,
    MixinActThemes? currentTheme,
    Brightness? brightness,
    bool forceBrightnessValue = false,
    String? appVersion,
    OcptFirstWeekday? firstWeekday,
    String? deviceName,
    bool? isModeHelpAutomatic,
  }) => OcptSettingsState(
    currentLocale: currentLocale ?? this.currentLocale,
    wantedLocale: wantedLocale ?? (forceWantedLocaleValue ? null : this.wantedLocale),
    currentTheme: currentTheme ?? this.currentTheme,
    brightness: brightness ?? (forceBrightnessValue ? null : this.brightness),
    appVersion: appVersion ?? this.appVersion,
    firstWeekday: firstWeekday ?? this.firstWeekday,
    deviceName: deviceName ?? this.deviceName,
    isModeHelpAutomatic: isModeHelpAutomatic ?? this.isModeHelpAutomatic,
  );

  /// {@macro act_intl_ui.MixinSetWantedLocaleState.copySetWantedLocaleState}
  @override
  OcptSettingsState copySetWantedLocaleState({
    Locale? currentLocale,
    Locale? wantedLocale,
    bool forceWantedLocaleValue = false,
  }) => copyWith(
    currentLocale: currentLocale,
    wantedLocale: wantedLocale,
    forceWantedLocaleValue: forceWantedLocaleValue,
  );

  /// {@macro act_themes_manager.MixinActThemesState.copyActThemesState}
  @override
  OcptSettingsState copyActThemesState({
    MixinActThemes? currentTheme,
    Brightness? brightness,
    bool forceBrightnessValue = false,
  }) => copyWith(
    currentTheme: currentTheme,
    brightness: brightness,
    forceBrightnessValue: forceBrightnessValue,
  );

  /// Get this state with the help of the modes opening by itself or not, as [isAutomatic] says.
  OcptSettingsState copyWithModeHelpAutomatic({required bool isAutomatic}) =>
      copyWith(isModeHelpAutomatic: isAutomatic);

  /// Copy this state with the day a week starts on set to [firstWeekday].
  /// Get this state with [deviceName] as the name of this device.
  OcptSettingsState copyWithDeviceName({required String deviceName}) =>
      copyWith(deviceName: deviceName);

  /// Get this state with [firstWeekday] as the first day of the week.
  OcptSettingsState copyWithFirstWeekday({required OcptFirstWeekday firstWeekday}) =>
      copyWith(firstWeekday: firstWeekday);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    appVersion,
    firstWeekday,
    deviceName,
    isModeHelpAutomatic,
  ];
}
