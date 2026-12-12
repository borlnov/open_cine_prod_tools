// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// The photos and the notes of one topic, as the continuity view lists them.
class OcptOnSetContinuityGroup extends Equatable {
  /// The topic the notes are about.
  final OcptOnSetTopic topic;

  /// The photos of the topic, in the order they were added, listed before its notes.
  final List<OcptOnSetPhoto> photos;

  /// The notes of the topic, in the order they were written.
  final List<OcptOnSetNote> notes;

  /// Class constructor
  const OcptOnSetContinuityGroup({
    required this.topic,
    this.photos = const [],
    required this.notes,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [topic, photos, notes];
}

/// A character of a sequence, as the continuity view offers it: the role and its name.
typedef OcptOnSetContinuityCharacter = ({String roleId, String name});

/// Get the live [notes] that belong to the sequence [sequence]: the notes about the sequence itself
/// and the notes about any of its shots, in the order they were written.
List<OcptOnSetNote> ocptOnSetNotesOfSequence({
  required Iterable<OcptOnSetNote> notes,
  required OcptSceneShotSequence sequence,
}) {
  final shotIds = {for (final shot in sequence.shots) shot.id};

  return [
    for (final note in notes)
      if (note.sceneId == sequence.sceneId ||
          (note.shotId != null && shotIds.contains(note.shotId)))
        note,
  ];
}

/// Get the live on-set [photos] that belong to the sequence [sequence]: the photos about the
/// sequence itself, about any of its shots and about a take of one of them ([takeShotIds] says
/// which shot each take belongs to), in the order they were added.
List<OcptOnSetPhoto> ocptOnSetPhotosOfSequence({
  required Iterable<OcptOnSetPhoto> photos,
  required OcptSceneShotSequence sequence,
  Map<String, String> takeShotIds = const {},
}) {
  final shotIds = {for (final shot in sequence.shots) shot.id};

  return [
    for (final photo in photos)
      if (photo.sceneId == sequence.sceneId ||
          (photo.shotId != null && shotIds.contains(photo.shotId)) ||
          (photo.takeId != null && shotIds.contains(takeShotIds[photo.takeId])))
        photo,
  ];
}

/// Get the characters of [sequence], each once, in the order the shots name them, followed by the
/// characters only a note or a photo names ([notes] and [photos], whose names [nameOfRole]
/// answers).
List<OcptOnSetContinuityCharacter> ocptOnSetSequenceCharacters({
  required OcptSceneShotSequence sequence,
  required Iterable<OcptOnSetNote> notes,
  Iterable<OcptOnSetPhoto> photos = const [],
  required String? Function(String roleId) nameOfRole,
}) {
  final seen = <String>{};
  final characters = <OcptOnSetContinuityCharacter>[];
  for (final shot in sequence.shots) {
    for (var index = 0; index < shot.characterRoleIds.length; index++) {
      final roleId = shot.characterRoleIds[index];
      if (seen.add(roleId)) {
        characters.add((roleId: roleId, name: shot.characters[index]));
      }
    }
  }

  for (final roleId in [
    for (final note in notes) note.roleId,
    for (final photo in photos) photo.roleId,
  ]) {
    final name = roleId == null ? null : nameOfRole(roleId);
    if (roleId != null && name != null && seen.add(roleId)) {
      characters.add((roleId: roleId, name: name));
    }
  }

  return characters;
}

/// Group [notes] and [photos] by topic, in the order of the topics, those of a topic in the order
/// given. When [roleId] is not null only those naming that character stay. A topic with neither a
/// note nor a photo is left out.
List<OcptOnSetContinuityGroup> ocptOnSetContinuityGroups({
  required Iterable<OcptOnSetNote> notes,
  Iterable<OcptOnSetPhoto> photos = const [],
  String? roleId,
}) {
  final groups = <OcptOnSetContinuityGroup>[];
  for (final topic in OcptOnSetTopic.values) {
    final ofTopic = [
      for (final note in notes)
        if (note.topic == topic && (roleId == null || note.roleId == roleId)) note,
    ];
    final photosOfTopic = [
      for (final photo in photos)
        if (photo.topic == topic && (roleId == null || photo.roleId == roleId)) photo,
    ];
    if (ofTopic.isNotEmpty || photosOfTopic.isNotEmpty) {
      groups.add(OcptOnSetContinuityGroup(topic: topic, photos: photosOfTopic, notes: ofTopic));
    }
  }

  return groups;
}

/// Get the rank, counted from 1, of the image shot [shotId] among the image shots of [sequence], or
/// null when it is not one of them (a planned sound-only take, a shot of another sequence).
int? ocptOnSetShotRankIn(OcptShotSequence sequence, String shotId) {
  final images = sequence.imageShots;
  final index = images.indexWhere((OcptShot shot) => shot.id == shotId);

  return index < 0 ? null : index + 1;
}
