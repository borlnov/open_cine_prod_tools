// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The state of `OcptOnSetShotBloc`: whether the last write of the view failed.
class OcptOnSetShotState extends BlocStateForMixin<OcptOnSetShotState> {
  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetShotState({required this.hasWriteError});

  /// Build the state of a bloc that has failed at nothing.
  const OcptOnSetShotState.init() : hasWriteError = false;

  /// Copy this state, replacing [hasWriteError] when given.
  @override
  OcptOnSetShotState copyWith({bool? hasWriteError}) =>
      OcptOnSetShotState(hasWriteError: hasWriteError ?? this.hasWriteError);

  /// Copy this state as one whose write failed.
  OcptOnSetShotState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetShotState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, hasWriteError];
}
