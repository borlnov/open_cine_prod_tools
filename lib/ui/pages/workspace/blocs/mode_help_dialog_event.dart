// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events of `OcptModeHelpDialogBloc`: what the open dialog of a help leaves behind.
sealed class OcptModeHelpDialogEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptModeHelpDialogEvent();
}

/// Turn the automatic help of every mode on or off, as the checkbox of the dialog was changed.
class OcptModeHelpDialogAutomaticChangedEvent extends OcptModeHelpDialogEvent {
  /// Whether the help opens by itself the first time a mode is opened.
  final bool isAutomatic;

  /// Class constructor
  const OcptModeHelpDialogAutomaticChangedEvent({required this.isAutomatic});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isAutomatic];
}

/// Tell that the dialog was closed, however it was: the mode is then seen.
class OcptModeHelpDialogClosedEvent extends OcptModeHelpDialogEvent {
  /// Class constructor
  const OcptModeHelpDialogClosedEvent();
}
