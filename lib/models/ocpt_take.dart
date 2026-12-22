// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// One take, as the on-set mode reads it: a take of a shot, or a sound-only take.
class OcptTake extends Equatable {
  /// The deterministic id of the take.
  final String id;

  /// What the take records: a picture, or sound alone.
  final OcptTakeKind kind;

  /// The nature of a sound-only take, or null for a picture take.
  final OcptSoundOnlyKind? soundOnlyKind;

  /// The id of the shot the take is a take of; for a sound-only take improvised on set, the shot it
  /// is attached to, if any.
  final String? shotId;

  /// The id of the take an improvised sound-only take completes, or null.
  final String? relatedTakeId;

  /// The id of the location an improvised sound-only take is attached to, or null.
  final String? locationId;

  /// The id of the set an improvised sound-only take is attached to, or null.
  final String? setId;

  /// The free label of a sound-only take, or an empty text.
  final String label;

  /// The ids of the sequences a sound-only take is attached to.
  final List<String> sceneIds;

  /// The number announced for the take.
  final int takeNumber;

  /// The id of the shooting day the take was made on.
  final String shootingDayId;

  /// What the script supervisor decided about the take.
  final OcptTakeVerdict verdict;

  /// Whether the take is circled: kept for the edit.
  final bool isCircled;

  /// Whether the take was shot without sound.
  final bool isMos;

  /// How long the take ran in milliseconds, or null while it was not timed.
  final int? durationMs;

  /// When the take was created.
  final DateTime recordedAt;

  /// Tell whether the take records sound alone.
  bool get isSoundOnly => kind == OcptTakeKind.soundOnly;

  /// Tell whether the take is a sound-only take improvised on set: it is not a take of any shot,
  /// whatever its [shotId] says.
  bool get isImprovisedSoundOnly =>
      ocptIsImprovisedSoundOnlyTake(kind: kind, id: id, shotId: shotId, takeNumber: takeNumber);

  /// Class constructor
  const OcptTake({
    required this.id,
    this.kind = OcptTakeKind.picture,
    this.soundOnlyKind,
    required this.shotId,
    this.relatedTakeId,
    this.locationId,
    this.setId,
    this.label = '',
    this.sceneIds = const [],
    required this.takeNumber,
    required this.shootingDayId,
    required this.verdict,
    required this.isCircled,
    required this.isMos,
    required this.durationMs,
    required this.recordedAt,
  });

  /// Build an [OcptTake] from its stored [row] and the ids of the sequences [sceneIds] it is
  /// attached to.
  factory OcptTake.fromRow(OcptTakeRow row, {List<String> sceneIds = const []}) => OcptTake(
    id: row.id,
    kind: row.kind,
    soundOnlyKind: row.soundOnlyKind,
    shotId: row.shotId,
    relatedTakeId: row.relatedTakeId,
    locationId: row.locationId,
    setId: row.setId,
    label: row.label,
    sceneIds: sceneIds,
    takeNumber: row.takeNumber,
    shootingDayId: row.shootingDayId,
    verdict: row.result,
    isCircled: row.isCircled,
    isMos: row.isMos,
    durationMs: row.durationMs,
    recordedAt: row.recordedAt,
  );

  /// Copy this take as one that ran [durationMs] milliseconds.
  OcptTake copyWithDuration({required int durationMs}) => OcptTake(
    id: id,
    kind: kind,
    soundOnlyKind: soundOnlyKind,
    shotId: shotId,
    relatedTakeId: relatedTakeId,
    locationId: locationId,
    setId: setId,
    label: label,
    sceneIds: sceneIds,
    takeNumber: takeNumber,
    shootingDayId: shootingDayId,
    verdict: verdict,
    isCircled: isCircled,
    isMos: isMos,
    durationMs: durationMs,
    recordedAt: recordedAt,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptTake(kind: $kind, shotId: $shotId, takeNumber: $takeNumber, verdict: $verdict)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    kind,
    soundOnlyKind,
    shotId,
    relatedTakeId,
    locationId,
    setId,
    label,
    sceneIds,
    takeNumber,
    shootingDayId,
    verdict,
    isCircled,
    isMos,
    durationMs,
    recordedAt,
  ];
}
