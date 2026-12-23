// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// The events of `OcptOnSetTakesBloc`: what is done to the takes of the shot shown.
sealed class OcptOnSetTakesEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetTakesEvent();
}

/// Create the next take of the shot being shot on the day the mode follows, and show it.
class OcptOnSetTakeAddedEvent extends OcptOnSetTakesEvent {
  /// Class constructor
  const OcptOnSetTakeAddedEvent();
}

/// Look at the take [takeNumber] of the shot shown, or at the last one when it is null.
class OcptOnSetTakeReviewedEvent extends OcptOnSetTakesEvent {
  /// The number of the take to look at, or null for the last one.
  final int? takeNumber;

  /// Class constructor
  const OcptOnSetTakeReviewedEvent({required this.takeNumber});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeNumber];
}

/// Start timing the take [takeId].
class OcptOnSetTakeTimerStartedEvent extends OcptOnSetTakesEvent {
  /// The id of the take to time.
  final String takeId;

  /// Class constructor
  const OcptOnSetTakeTimerStartedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Stop timing the take [takeId] and write how long it ran.
class OcptOnSetTakeTimerStoppedEvent extends OcptOnSetTakesEvent {
  /// The id of the take being timed.
  final String takeId;

  /// Class constructor
  const OcptOnSetTakeTimerStoppedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Say what the script supervisor thinks of the take [takeId]: [verdict], or no verdict when it
/// is already the one the take carries.
class OcptOnSetTakeVerdictSelectedEvent extends OcptOnSetTakesEvent {
  /// The id of the take judged.
  final String takeId;

  /// The verdict pressed.
  final OcptTakeVerdict verdict;

  /// Class constructor
  const OcptOnSetTakeVerdictSelectedEvent({required this.takeId, required this.verdict});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, verdict];
}

/// Circle the take [takeId], or take its circle off.
class OcptOnSetTakeCircledToggledEvent extends OcptOnSetTakesEvent {
  /// The id of the take to circle.
  final String takeId;

  /// Class constructor
  const OcptOnSetTakeCircledToggledEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Delete the take [takeId], once the person has confirmed it.
class OcptOnSetTakeDeletedEvent extends OcptOnSetTakesEvent {
  /// The id of the take to delete.
  final String takeId;

  /// Class constructor
  const OcptOnSetTakeDeletedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Make [takeNumber] the number of the next take, when it is above the one that would come.
class OcptOnSetTakeSkipRequestedEvent extends OcptOnSetTakesEvent {
  /// The number the next take must carry.
  final int takeNumber;

  /// Class constructor
  const OcptOnSetTakeSkipRequestedEvent({required this.takeNumber});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeNumber];
}

/// Dismiss the write error the view showed.
class OcptOnSetTakesWriteErrorDismissedEvent extends OcptOnSetTakesEvent {
  /// Class constructor
  const OcptOnSetTakesWriteErrorDismissedEvent();
}
