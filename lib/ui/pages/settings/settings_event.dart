// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_first_weekday.dart';

/// The events handled by `OcptSettingsBloc` on its own account.
///
/// The locale and the brightness are **not** among them: both ride the ACT mixins the bloc mixes
/// in (`MixinSetWantedLocaleBloc`, `MixinActThemesBloc`), which carry their own events and apply
/// their changes app-wide. Only the preferences this app persists itself go through here.
sealed class OcptSettingsEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptSettingsEvent();
}

/// Request storing [firstWeekday] as the app-wide day a week starts on.
class OcptSettingsFirstWeekdayChangedEvent extends OcptSettingsEvent {
  /// The day a week is to start on from now on.
  final OcptFirstWeekday firstWeekday;

  /// Class constructor
  const OcptSettingsFirstWeekdayChangedEvent({required this.firstWeekday});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, firstWeekday];
}

/// Request storing [name] as the name of this device for syncing.
class OcptSettingsDeviceNameChangedEvent extends OcptSettingsEvent {
  /// The name the person gave the device; blank forgets it.
  final String name;

  /// Class constructor
  const OcptSettingsDeviceNameChangedEvent({required this.name});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, name];
}

/// Turn the help that opens by itself when a mode is opened on or off, for every mode.
///
/// Turning it on shows each mode's help again at its next opening.
class OcptSettingsModeHelpChangedEvent extends OcptSettingsEvent {
  /// Whether the help of a mode opens by itself the first time the mode is opened.
  final bool isAutomatic;

  /// Class constructor
  const OcptSettingsModeHelpChangedEvent({required this.isAutomatic});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isAutomatic];
}
