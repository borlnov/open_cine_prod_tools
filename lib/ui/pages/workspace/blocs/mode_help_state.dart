// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_mode_help_cause.dart';

/// The state of `OcptModeHelpBloc`: the help of one mode, whether it is asked to open now, and the
/// preference of this device.
class OcptModeHelpState extends BlocStateForMixin<OcptModeHelpState> {
  /// Whether the opening of the mode was decided: it is decided once per opening of the mode.
  final bool hasEvaluated;

  /// Why the help is asked to open, or null while it is not.
  final OcptModeHelpCause? request;

  /// Whether the help opens by itself the first time a mode is opened, as last read. It is read
  /// again with every request, so that the dialog opens on what is stored.
  final bool isAutomatic;

  /// Class constructor
  const OcptModeHelpState({
    required this.hasEvaluated,
    required this.request,
    required this.isAutomatic,
  });

  /// Build the state of a mode whose opening was not decided yet.
  const OcptModeHelpState.init() : hasEvaluated = false, request = null, isAutomatic = true;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptModeHelpState copyWith({
    bool? hasEvaluated,
    OcptModeHelpCause? request,
    bool forceRequestValue = false,
    bool? isAutomatic,
  }) => OcptModeHelpState(
    hasEvaluated: hasEvaluated ?? this.hasEvaluated,
    request: forceRequestValue ? request : (request ?? this.request),
    isAutomatic: isAutomatic ?? this.isAutomatic,
  );

  /// Copy this state with the opening decided and the help asked for [cause], or not asked for
  /// at all when [cause] is null.
  OcptModeHelpState copyWithEvaluated({required OcptModeHelpCause? cause, required bool isAuto}) =>
      copyWith(hasEvaluated: true, request: cause, forceRequestValue: true, isAutomatic: isAuto);

  /// Copy this state with the help asked for [cause], on the preference [isAuto].
  OcptModeHelpState copyWithRequested({required OcptModeHelpCause cause, required bool isAuto}) =>
      copyWith(request: cause, isAutomatic: isAuto);

  /// Copy this state with the request taken up.
  OcptModeHelpState copyWithRequestHandled() => copyWith(forceRequestValue: true);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, hasEvaluated, request, isAutomatic];
}
