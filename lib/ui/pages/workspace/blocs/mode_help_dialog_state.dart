// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The state of `OcptModeHelpDialogBloc`: the preference the checkbox of the open dialog holds, and
/// whether the closing of the dialog has been written.
class OcptModeHelpDialogState extends BlocStateForMixin<OcptModeHelpDialogState> {
  /// Whether the help opens by itself the first time a mode is opened, as last written.
  final bool isAutomatic;

  /// Whether the mode was remembered as seen, once the dialog was closed.
  final bool isSettled;

  /// Class constructor
  const OcptModeHelpDialogState({required this.isAutomatic, required this.isSettled});

  /// Build the state of a dialog that was just opened on the preference [isAutomatic].
  const OcptModeHelpDialogState.init({required this.isAutomatic}) : isSettled = false;

  /// Copy this state, replacing the given fields.
  @override
  OcptModeHelpDialogState copyWith({bool? isAutomatic, bool? isSettled}) => OcptModeHelpDialogState(
    isAutomatic: isAutomatic ?? this.isAutomatic,
    isSettled: isSettled ?? this.isSettled,
  );

  /// Copy this state with the preference [isAutomatic] written.
  OcptModeHelpDialogState copyWithAutomatic({required bool isAutomatic}) =>
      copyWith(isAutomatic: isAutomatic);

  /// Copy this state with the closing of the dialog written.
  OcptModeHelpDialogState copyWithSettled() => copyWith(isSettled: true);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, isAutomatic, isSettled];
}
