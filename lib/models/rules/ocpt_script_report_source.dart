// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_places.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';

/// Everything the script supervisor's report is built from: what the on-set mode already holds of
/// the shoot.
class OcptScriptReportSource extends Equatable {
  /// The schedule and the shot lists together: the days, what each day placed, the shots, their
  /// sequences and the episodes.
  final OcptSchedulePlanSnapshot plan;

  /// The live takes of each shot by the shot's id, in take number order: the picture takes and the
  /// takes of a planned sound-only shot.
  final Map<String, List<OcptTake>> takesByShotId;

  /// The live sound-only takes improvised on set, in the order they were made.
  final List<OcptTake> soundOnlyTakes;

  /// Every live tag of every take.
  final List<OcptTakeTag> tags;

  /// The recording devices, their reels, their cards and what each recorded of each take.
  final OcptOnSetMedia media;

  /// Every live continuity note.
  final List<OcptOnSetNote> notes;

  /// Every live on-set photo.
  final List<OcptOnSetPhoto> photos;

  /// The locations and the sets a sound can be attached to.
  final OcptOnSetPlaces places;

  /// Class constructor
  const OcptScriptReportSource({
    required this.plan,
    required this.takesByShotId,
    this.soundOnlyTakes = const [],
    this.tags = const [],
    this.media = OcptOnSetMedia.empty,
    this.notes = const [],
    this.photos = const [],
    this.places = OcptOnSetPlaces.empty,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportSource(shots: ${takesByShotId.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    plan,
    takesByShotId,
    soundOnlyTakes,
    tags,
    media,
    notes,
    photos,
    places,
  ];
}
