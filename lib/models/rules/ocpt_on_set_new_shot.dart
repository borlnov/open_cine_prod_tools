// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';

/// How long after a shot added on set arrived another device's creation of one in the same
/// sequence is taken for the same gesture made twice: the window of the duplicate alert, before
/// and after.
const ocptOnSetDuplicateWindow = Duration(minutes: 2);

/// A sequence the day shoots, as the new shot sheet lists it.
typedef OcptOnSetDaySequence = ({
  String sceneId,
  String displayNumber,
  String heading,
  int imageShotCount,
});

/// A shot another device added on set, as this device saw it arrive.
typedef OcptOnSetArrival = ({String shotId, String deviceId, DateTime arrivedAt});

/// A shot this device added on set: the sequence it joined and the moment it was created.
typedef OcptOnSetOwnCreation = ({String sceneId, DateTime createdAt});

/// Get the sequences the day [lines] holds a shot of, in the order they first appear, each with
/// its number, its heading and how many image shots it has among [shotLists].
///
/// A shot with no sequence (an orphan) names none.
List<OcptOnSetDaySequence> ocptOnSetDaySequences(
  List<OcptShotListSnapshot> shotLists,
  List<OcptOnSetLine> lines,
) {
  final sequencesById = {
    for (final list in shotLists)
      for (final sequence in list.sequences)
        if (sequence is OcptSceneShotSequence) sequence.sceneId: sequence,
  };

  final seen = <String>{};
  final sequences = <OcptOnSetDaySequence>[];
  for (final line in lines) {
    final sceneId = line is OcptOnSetShotLine ? line.shot.sceneId : null;
    final sequence = sceneId == null ? null : sequencesById[sceneId];
    if (sequence == null || !seen.add(sequence.sceneId)) {
      continue;
    }

    sequences.add((
      sceneId: sequence.sceneId,
      displayNumber: sequence.displaySceneNumber,
      heading: sequence.heading,
      imageShotCount: sequence.shotCount,
    ));
  }

  return sequences;
}

/// Get the code the next shot added to [sequence] will get: its number then the next rank of the
/// image shots, which is what the shot list will read off the order.
String ocptOnSetNextShotCode(OcptOnSetDaySequence sequence) =>
    '${sequence.displayNumber}/${sequence.imageShotCount + 1}';

/// Get the arrival, among [arrivals], that the sheet adding a shot to the sequence [sceneId] warns
/// of at [now]: the latest one in that sequence that came less than [ocptOnSetDuplicateWindow]
/// ago and was not [dismissedShotIds]-ed; null when there is none.
///
/// [sceneIdOf] gives the sequence of a shot, null when it is gone.
OcptOnSetArrival? ocptOnSetRecentArrival({
  required Iterable<OcptOnSetArrival> arrivals,
  required String sceneId,
  required DateTime now,
  required String? Function(String shotId) sceneIdOf,
  Set<String> dismissedShotIds = const {},
}) {
  OcptOnSetArrival? found;
  for (final arrival in arrivals) {
    final isRecent = now.difference(arrival.arrivedAt) < ocptOnSetDuplicateWindow;
    if (isRecent &&
        !dismissedShotIds.contains(arrival.shotId) &&
        sceneIdOf(arrival.shotId) == sceneId &&
        (found == null || arrival.arrivedAt.isAfter(found.arrivedAt))) {
      found = arrival;
    }
  }

  return found;
}

/// Get the shot of another device that came within [ocptOnSetDuplicateWindow] after one of this
/// device's own creations in the same sequence, with that creation's shot id; null when there is
/// none.
///
/// Only a creation whose shot is still [isOwnLive] counts, and an arrival still [isArrivalLive]
/// that was not [dismissedShotIds]-ed. The latest arrival wins.
({String ownShotId, OcptOnSetArrival arrival})? ocptOnSetArrivalAfterOwn({
  required Iterable<OcptOnSetArrival> arrivals,
  required Map<String, OcptOnSetOwnCreation> creations,
  required String? Function(String shotId) sceneIdOf,
  required bool Function(String shotId) isOwnLive,
  required bool Function(String shotId) isArrivalLive,
  Set<String> dismissedShotIds = const {},
}) {
  ({String ownShotId, OcptOnSetArrival arrival})? found;
  for (final arrival in arrivals) {
    if (dismissedShotIds.contains(arrival.shotId) ||
        !isArrivalLive(arrival.shotId) ||
        (found != null && !arrival.arrivedAt.isAfter(found.arrival.arrivedAt))) {
      continue;
    }

    for (final entry in creations.entries) {
      final elapsed = arrival.arrivedAt.difference(entry.value.createdAt);
      if (isOwnLive(entry.key) &&
          !elapsed.isNegative &&
          elapsed <= ocptOnSetDuplicateWindow &&
          sceneIdOf(arrival.shotId) == entry.value.sceneId) {
        found = (ownShotId: entry.key, arrival: arrival);
        break;
      }
    }
  }

  return found;
}

/// Get the id of the sequence the new shot is added to: the one [chosenSceneId] picked, else the
/// one of the current shot ([currentSceneId]), else the first one of the day, among [sequences];
/// null when the day holds no sequence to add to.
String? ocptOnSetNewShotSceneId({
  required List<OcptOnSetDaySequence> sequences,
  required String? currentSceneId,
  required String? chosenSceneId,
}) {
  bool isOffered(String? sceneId) =>
      sceneId != null && sequences.any((sequence) => sequence.sceneId == sceneId);

  if (isOffered(chosenSceneId)) {
    return chosenSceneId;
  }

  if (isOffered(currentSceneId)) {
    return currentSceneId;
  }

  return sequences.firstOrNull?.sceneId;
}

/// A character a shot can be given: the role it comes from and the name it goes by.
typedef OcptOnSetCharacter = ({String roleId, String name});

/// Get the characters the shot sheet offers, among [shotLists]: every role a shot of the project
/// has, once, by name.
List<OcptOnSetCharacter> ocptOnSetKnownCharacters(List<OcptShotListSnapshot> shotLists) {
  final namesByRoleId = <String, String>{};
  for (final list in shotLists) {
    for (final shot in list.shotsById.values) {
      for (var index = 0; index < shot.characterRoleIds.length; index++) {
        if (index < shot.characters.length) {
          namesByRoleId.putIfAbsent(shot.characterRoleIds[index], () => shot.characters[index]);
        }
      }
    }
  }

  return [for (final entry in namesByRoleId.entries) (roleId: entry.key, name: entry.value)]
    ..sort((a, b) => a.name.compareTo(b.name));
}
