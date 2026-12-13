// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// What a shooting day has done, read from the shots the schedule placed on it and from their
/// takes.
class OcptOnSetDayProgress extends Equatable {
  /// How many shots the schedule placed on the day, sound-only takes included.
  final int plannedCount;

  /// The shots shot this day ([ocptOnSetIsShotThisDay]), in the order of the day.
  final List<OcptShot> shotThisDay;

  /// The shots of the day that were shot again this day ([ocptOnSetIsShotRetakenThisDay]).
  final List<OcptShot> retakenThisDay;

  /// The shots of the day the crew said are to be redone.
  final List<OcptShot> toRedo;

  /// The shots of the day still flagged as to be completed: added on set, or changed since.
  final List<OcptShot> toComplete;

  /// Get how many shots were shot this day.
  int get shotCount => shotThisDay.length;

  /// Class constructor
  const OcptOnSetDayProgress({
    required this.plannedCount,
    required this.shotThisDay,
    required this.retakenThisDay,
    required this.toRedo,
    required this.toComplete,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [plannedCount, shotThisDay, retakenThisDay, toRedo, toComplete];
}

/// Tell whether [shot] was shot on day [dayId]: it is validated and either the latest of its
/// [takes] was made that day, or it has no take and the schedule placed it on that day
/// ([isPlacedOnDay]).
///
/// The latest take is the one with the highest number: a shot redone on a later day was shot that
/// later day, no longer this one.
bool ocptOnSetIsShotThisDay({
  required OcptShot shot,
  required List<OcptTake> takes,
  required String dayId,
  required bool isPlacedOnDay,
}) {
  if (shot.status != OcptShotStatus.shot) {
    return false;
  }

  if (takes.isEmpty) {
    return isPlacedOnDay;
  }

  return _latestOf(takes).shootingDayId == dayId;
}

/// Tell whether [takes] hold a take made on day [dayId] and a take made on an earlier day, the
/// days being ranked by [dayRankById] (the position of each day in the schedule). A take whose day
/// has no rank (a deleted day) counts as neither.
bool ocptOnSetIsShotRetakenThisDay({
  required List<OcptTake> takes,
  required String dayId,
  required Map<String, int> dayRankById,
}) {
  final rank = dayRankById[dayId];
  if (rank == null) {
    return false;
  }

  final isThisDay = takes.any((take) => take.shootingDayId == dayId);
  final isEarlier = takes.any((take) {
    final takeRank = dayRankById[take.shootingDayId];

    return takeRank != null && takeRank < rank;
  });

  return isThisDay && isEarlier;
}

/// Tell whether [shot] is to be redone.
bool ocptOnSetIsShotToRedo(OcptShot shot) => shot.status == OcptShotStatus.retake;

/// Tell whether [shot] is still to be completed.
bool ocptOnSetIsShotToComplete(OcptShot shot) => shot.needsCheck;

/// Read what day [dayId] has done among [dayShots], the shots the schedule placed on it (each once,
/// in the order of the day), from their takes ([takesByShotId]) and the rank of each day
/// ([dayRankById]).
OcptOnSetDayProgress ocptOnSetDayProgress({
  required List<OcptShot> dayShots,
  required Map<String, List<OcptTake>> takesByShotId,
  required String dayId,
  required Map<String, int> dayRankById,
}) {
  List<OcptTake> takesOf(OcptShot shot) => takesByShotId[shot.id] ?? const [];

  return OcptOnSetDayProgress(
    plannedCount: dayShots.length,
    shotThisDay: [
      for (final shot in dayShots)
        if (ocptOnSetIsShotThisDay(
          shot: shot,
          takes: takesOf(shot),
          dayId: dayId,
          isPlacedOnDay: true,
        ))
          shot,
    ],
    retakenThisDay: [
      for (final shot in dayShots)
        if (ocptOnSetIsShotRetakenThisDay(
          takes: takesOf(shot),
          dayId: dayId,
          dayRankById: dayRankById,
        ))
          shot,
    ],
    toRedo: [
      for (final shot in dayShots)
        if (ocptOnSetIsShotToRedo(shot)) shot,
    ],
    toComplete: [
      for (final shot in dayShots)
        if (ocptOnSetIsShotToComplete(shot)) shot,
    ],
  );
}

/// Get the take of [takes] that carries the highest number.
OcptTake _latestOf(List<OcptTake> takes) =>
    takes.reduce((latest, take) => take.takeNumber > latest.takeNumber ? take : latest);
