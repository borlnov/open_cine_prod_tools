// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The state of `OcptProductionInspectorBloc`: it holds nothing of its own yet, the sheet showing
/// the mode's selection and the bloc existing for the writes made from it.
class OcptProductionInspectorState extends BlocStateForMixin<OcptProductionInspectorState> {
  /// Class constructor
  const OcptProductionInspectorState();

  /// Build the state of a bloc that has written nothing yet.
  const OcptProductionInspectorState.init();

  /// Copy this state: there is nothing to replace.
  @override
  OcptProductionInspectorState copyWith() => this;

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props];
}
