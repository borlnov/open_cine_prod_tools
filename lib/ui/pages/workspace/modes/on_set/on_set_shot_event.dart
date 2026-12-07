// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events of `OcptOnSetShotBloc`: what is done to the shot being shot.
sealed class OcptOnSetShotEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetShotEvent();
}

/// Make [shotId] the shot being shot on the day the mode follows.
class OcptOnSetShotDesignatedEvent extends OcptOnSetShotEvent {
  /// The id of the shot to designate.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotDesignatedEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Say that [shotId] is done: its status becomes shot.
class OcptOnSetShotValidatedEvent extends OcptOnSetShotEvent {
  /// The id of the shot to validate.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotValidatedEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Take the validation of [shotId] back: its status becomes to shoot again.
class OcptOnSetShotValidationUndoneEvent extends OcptOnSetShotEvent {
  /// The id of the shot whose validation is undone.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotValidationUndoneEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Say that [shotId] is to be shot again: its status becomes retake, and nothing else changes.
class OcptOnSetShotRedoRequestedEvent extends OcptOnSetShotEvent {
  /// The id of the shot to redo.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotRedoRequestedEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Dismiss the write error the view showed.
class OcptOnSetShotWriteErrorDismissedEvent extends OcptOnSetShotEvent {
  /// Class constructor
  const OcptOnSetShotWriteErrorDismissedEvent();
}
