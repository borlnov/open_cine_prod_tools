// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// The word the id of an improvised sound-only take carries between its day and its number.
const _ocptSoundOnlyIdWord = 'sound';

/// Get the deterministic id of the improvised sound-only take number [takeNumber] of the shooting
/// day [shootingDayId]: the same on every replica, so two devices recording the same one write the
/// same row.
String ocptSoundOnlyTakeId({required String shootingDayId, required int takeNumber}) =>
    ocptDeterministicLinkId(
      tableName: 'takes',
      parentIds: [shootingDayId, _ocptSoundOnlyIdWord, '$takeNumber'],
    );

/// Tell whether the take [id] is a sound-only take **improvised on set**, given what its row says.
///
/// A take of a planned sound-only shot is keyed like a picture take, over its shot and its number
/// ([ocptTakeId]); an improvised one is keyed over its day, so its [shotId] is only an attachment
/// the script supervisor may change. Nothing else tells them apart, so this reads the id: a
/// sound-only take whose id is not the one its own shot and number would give is improvised.
bool ocptIsImprovisedSoundOnlyTake({
  required OcptTakeKind kind,
  required String id,
  required String? shotId,
  required int takeNumber,
}) =>
    kind == OcptTakeKind.soundOnly &&
    (shotId == null || id != ocptTakeId(shotId: shotId, takeNumber: takeNumber));

/// What a sound-only take is attached to: all of it optional, all of it combinable.
class OcptSoundOnlyAttachments {
  /// An attachment to nothing.
  static const none = OcptSoundOnlyAttachments();

  /// The id of the shot, or null.
  final String? shotId;

  /// The id of the take it completes, or null.
  final String? relatedTakeId;

  /// The ids of the sequences, none by default.
  final List<String> sceneIds;

  /// The id of the location, or null.
  final String? locationId;

  /// The id of the set, or null.
  final String? setId;

  /// Class constructor
  const OcptSoundOnlyAttachments({
    this.shotId,
    this.relatedTakeId,
    this.sceneIds = const [],
    this.locationId,
    this.setId,
  });
}

/// The take the last picture take of the shot being shot is, as far as proposing an attachment
/// goes: its id, its shot and whether the sound recorders judged it flawed (no good or partly
/// good).
typedef OcptSoundOnlyLastTake = ({String id, String shotId, bool isFlawedForSound});

/// Get what the application proposes a sound-only take of [kind] to be attached to, which the
/// script supervisor removes with one touch.
///
/// - **Wild lines**: the shot being shot ([currentShotId]) and, when its last take was flawed at
///   the sound ([lastTake]), that take.
/// - **Ambience** and **room tone**: the set of the slot being shot ([slotSetId]), failing that
///   its location ([slotLocationId]); no sequence.
/// - **Effect**: the sequence of the shot being shot ([currentSceneId]).
///
/// Whatever is not known is left out: no proposal is better than a wrong one.
OcptSoundOnlyAttachments ocptProposeSoundOnlyAttachments({
  required OcptSoundOnlyKind kind,
  required String? currentShotId,
  required String? currentSceneId,
  required OcptSoundOnlyLastTake? lastTake,
  required String? slotSetId,
  required String? slotLocationId,
}) => switch (kind) {
  OcptSoundOnlyKind.wildLines => OcptSoundOnlyAttachments(
    shotId: currentShotId,
    relatedTakeId: lastTake != null && lastTake.isFlawedForSound && lastTake.shotId == currentShotId
        ? lastTake.id
        : null,
  ),
  OcptSoundOnlyKind.ambience || OcptSoundOnlyKind.roomTone =>
    slotSetId != null
        ? OcptSoundOnlyAttachments(setId: slotSetId)
        : OcptSoundOnlyAttachments(locationId: slotLocationId),
  OcptSoundOnlyKind.effect => OcptSoundOnlyAttachments(
    sceneIds: [if (currentSceneId != null) currentSceneId],
  ),
};

/// Tell whether a sound-only take of [kind] has a verdict of the script supervisor and can be
/// circled: only the wild lines do. An ambience, a room tone or an effect has the opinion of the
/// recorders alone.
bool ocptSoundOnlyHasVerdict(OcptSoundOnlyKind? kind) => kind == OcptSoundOnlyKind.wildLines;

/// Tell whether one of [verdicts], the opinions of the recorders of a take, says no good or partly
/// good: a spoiled line is why the wild lines are recorded.
bool ocptIsFlawedForSound(Iterable<OcptTakeVerdict> verdicts) => verdicts.any(
  (verdict) => verdict == OcptTakeVerdict.noGood || verdict == OcptTakeVerdict.partial,
);

/// Get the label of the improvised sound-only take number [takeNumber], as every
/// place outside its own sheet says it: `J2 · Son seul 1`.
///
/// [dayTag] is the day as the schedule writes it (`J2`), and [soundOnlyWord] the words naming a
/// sound-only take: both come from the layer that has a `Tr`.
String ocptImprovisedSoundOnlyLabel({
  required String dayTag,
  required String soundOnlyWord,
  required int takeNumber,
}) => "$dayTag · $soundOnlyWord $takeNumber";
