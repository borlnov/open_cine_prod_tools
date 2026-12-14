// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_attachment.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// A sound-only take improvised on set, as the report lists it.
class OcptScriptReportSoundTake extends Equatable {
  /// The title of the take, which names its day: `J2 · Sound only 1`.
  final String title;

  /// The id of the take.
  final String takeId;

  /// The nature of the take.
  final OcptSoundOnlyKind kind;

  /// The free label of the take, or an empty text.
  final String label;

  /// What the take is attached to.
  final OcptScriptReportAttachment attachment;

  /// The files the recorders wrote, each as its folder then its number.
  final List<String> files;

  /// How long the take ran in milliseconds, or null while it was not timed.
  final int? durationMs;

  /// The verdict of the script supervisor, which only lines carry.
  final OcptTakeVerdict verdict;

  /// What the recorders think of their files, put together: no good when one of them says so.
  final OcptTakeVerdict recorderOpinion;

  /// Whether the take is circled.
  final bool isCircled;

  /// The words of the tags put on the take.
  final List<String> tags;

  /// How many photos name the take.
  final int photoCount;

  /// The number of the shooting day the take was made on.
  final int dayNumber;

  /// When the take was recorded, in local time.
  final DateTime recordedAt;

  /// Class constructor
  const OcptScriptReportSoundTake({
    required this.title,
    required this.takeId,
    required this.kind,
    required this.label,
    required this.attachment,
    required this.files,
    required this.durationMs,
    required this.verdict,
    required this.recorderOpinion,
    required this.isCircled,
    required this.tags,
    required this.photoCount,
    required this.dayNumber,
    required this.recordedAt,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportSoundTake($title)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    title,
    takeId,
    kind,
    label,
    attachment,
    files,
    durationMs,
    verdict,
    recorderOpinion,
    isCircled,
    tags,
    photoCount,
    dayNumber,
    recordedAt,
  ];
}
