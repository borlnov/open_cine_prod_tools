// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sound_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_take_row.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';

/// One shot of the report: its heading, the table of its takes, and what is printed under it.
class OcptScriptReportShot extends Equatable {
  /// The id of the shot.
  final String shotId;

  /// The code of the shot as the screen words it: `2/3`, or `2 · Sound only 1`.
  final String code;

  /// The shot size, or an empty text for a planned sound-only shot.
  final String shotSize;

  /// The nature of a planned sound-only shot, or null for a picture shot.
  final OcptSoundOnlyKind? soundOnlyKind;

  /// The description of the shot (its framing, or the title of a planned sound-only shot).
  final String description;

  /// The number of the sequence the shot belongs to, or an empty text for an orphan shot.
  final String sceneNumber;

  /// The heading of the sequence.
  final String sceneHeading;

  /// The set the shot is shot at, or null when the schedule names none.
  final String? setName;

  /// The lens the shot plans.
  final String plannedLens;

  /// Whether the shot is planned without sound.
  final bool isMos;

  /// Whether the shot was added on set and is still to be completed.
  final bool isAddedOnSet;

  /// Whether the shot is validated, to redo or not validated.
  final OcptShotStatus status;

  /// Whether the shot was shot again.
  final bool isRetaken;

  /// The useful time of the shot in milliseconds, or null when no take is circled or good.
  final int? usefulMs;

  /// The takes of the shot, in take number order.
  final List<OcptScriptReportTakeRow> takes;

  /// The sound-only takes of lines attached to the shot.
  final List<OcptScriptReportSoundTake> soundTakes;

  /// The continuity notes of the shot.
  final List<OcptScriptReportNote> notes;

  /// The sound-only takes of lines attached to the shot's sequence, which print after the last
  /// printed shot of that sequence: this one.
  final List<OcptScriptReportSoundTake> sequenceSoundTakes;

  /// The continuity notes of the whole sequence, which print after its last printed shot.
  final List<OcptScriptReportNote> sequenceNotes;

  /// Class constructor
  const OcptScriptReportShot({
    required this.shotId,
    required this.code,
    required this.shotSize,
    required this.soundOnlyKind,
    required this.description,
    required this.sceneNumber,
    required this.sceneHeading,
    required this.setName,
    required this.plannedLens,
    required this.isMos,
    required this.isAddedOnSet,
    required this.status,
    required this.isRetaken,
    required this.usefulMs,
    required this.takes,
    this.soundTakes = const [],
    this.notes = const [],
    this.sequenceSoundTakes = const [],
    this.sequenceNotes = const [],
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportShot(code: $code, takes: ${takes.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    shotId,
    code,
    shotSize,
    soundOnlyKind,
    description,
    sceneNumber,
    sceneHeading,
    setName,
    plannedLens,
    isMos,
    isAddedOnSet,
    status,
    isRetaken,
    usefulMs,
    takes,
    soundTakes,
    notes,
    sequenceSoundTakes,
    sequenceNotes,
  ];
}
