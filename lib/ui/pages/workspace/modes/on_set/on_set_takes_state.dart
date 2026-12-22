// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';

/// The state of `OcptOnSetTakesBloc`: which take of the shot shown is looked at, the number the
/// next take was told to carry, the takes being timed and whether the last write failed.
class OcptOnSetTakesState extends BlocStateForMixin<OcptOnSetTakesState> {
  /// The number of the take looked at, or null while the last take of the shot shown is.
  final int? reviewedTakeNumber;

  /// The number the next take carries instead of the one that would follow, or null.
  final int? skipToNumber;

  /// The instant each take being timed started at, by the take's id.
  final Map<String, DateTime> startedAtByTakeId;

  /// How long each take just stopped ran, in milliseconds, by the take's id, until the stored take
  /// carries it.
  final Map<String, int> stoppedDurationMsByTakeId;

  /// The instant the latest take stopped was stopped at, by the take's id, which tells a second tap
  /// on the stop from a deliberate start: it is kept after the stored take carries its duration.
  final Map<String, DateTime> stoppedAtByTakeId;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetTakesState({
    required this.reviewedTakeNumber,
    required this.skipToNumber,
    required this.startedAtByTakeId,
    required this.stoppedDurationMsByTakeId,
    required this.stoppedAtByTakeId,
    required this.hasWriteError,
  });

  /// Build the state of a bloc that looks at the last take, with the takes already being timed.
  const OcptOnSetTakesState.init({required this.startedAtByTakeId})
    : reviewedTakeNumber = null,
      skipToNumber = null,
      stoppedDurationMsByTakeId = const {},
      stoppedAtByTakeId = const {},
      hasWriteError = false;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetTakesState copyWith({
    int? reviewedTakeNumber,
    bool forceReviewedTakeNumberValue = false,
    int? skipToNumber,
    bool forceSkipToNumberValue = false,
    Map<String, DateTime>? startedAtByTakeId,
    Map<String, int>? stoppedDurationMsByTakeId,
    Map<String, DateTime>? stoppedAtByTakeId,
    bool? hasWriteError,
  }) => OcptOnSetTakesState(
    reviewedTakeNumber: forceReviewedTakeNumberValue
        ? reviewedTakeNumber
        : (reviewedTakeNumber ?? this.reviewedTakeNumber),
    skipToNumber: forceSkipToNumberValue ? skipToNumber : (skipToNumber ?? this.skipToNumber),
    startedAtByTakeId: startedAtByTakeId ?? this.startedAtByTakeId,
    stoppedDurationMsByTakeId: stoppedDurationMsByTakeId ?? this.stoppedDurationMsByTakeId,
    stoppedAtByTakeId: stoppedAtByTakeId ?? this.stoppedAtByTakeId,
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state looking at the take [takeNumber], or the last one when it is null.
  OcptOnSetTakesState copyWithReviewed({required int? takeNumber}) =>
      copyWith(reviewedTakeNumber: takeNumber, forceReviewedTakeNumberValue: true);

  /// Copy this state after a take was created: the last take is looked at and the number asked
  /// for was used.
  OcptOnSetTakesState copyWithTakeAdded() =>
      copyWith(forceReviewedTakeNumberValue: true, forceSkipToNumberValue: true);

  /// Copy this state with no number asked for, and everything else untouched.
  OcptOnSetTakesState copyWithSkipCleared() => copyWith(forceSkipToNumberValue: true);

  /// Copy this state with [takeNumber] as the number of the next take.
  OcptOnSetTakesState copyWithSkipTo({required int takeNumber}) =>
      copyWith(skipToNumber: takeNumber);

  /// Copy this state with nothing scoped to a shot: the last take is looked at and no number is
  /// asked for.
  OcptOnSetTakesState copyWithSelectionCleared() =>
      copyWith(forceReviewedTakeNumberValue: true, forceSkipToNumberValue: true);

  /// Copy this state with the takes being timed.
  OcptOnSetTakesState copyWithTimers({required Map<String, DateTime> startedAtByTakeId}) =>
      copyWith(startedAtByTakeId: startedAtByTakeId);

  /// Copy this state with the durations of the takes just stopped, and the instant the latest one
  /// was stopped at when [stoppedAtByTakeId] is given.
  OcptOnSetTakesState copyWithStopped({
    required Map<String, int> stoppedDurationMsByTakeId,
    Map<String, DateTime>? stoppedAtByTakeId,
  }) => copyWith(
    stoppedDurationMsByTakeId: stoppedDurationMsByTakeId,
    stoppedAtByTakeId: stoppedAtByTakeId,
  );

  /// Get [take] as it ran: with the duration just measured while the stored one is not written
  /// yet, else untouched.
  OcptTake takeAsStopped(OcptTake take) {
    final stopped = stoppedDurationMsByTakeId[take.id];

    return stopped == null || take.durationMs != null
        ? take
        : take.copyWithDuration(durationMs: stopped);
  }

  /// Copy this state as one whose write failed.
  OcptOnSetTakesState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetTakesState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    reviewedTakeNumber,
    skipToNumber,
    startedAtByTakeId,
    stoppedDurationMsByTakeId,
    stoppedAtByTakeId,
    hasWriteError,
  ];
}
