// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// The notes of one topic, as the continuity view lists them.
class OcptOnSetContinuityGroup extends Equatable {
  /// The topic the notes are about.
  final OcptOnSetTopic topic;

  /// The notes of the topic, in the order they were written.
  final List<OcptOnSetNote> notes;

  /// Class constructor
  const OcptOnSetContinuityGroup({required this.topic, required this.notes});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [topic, notes];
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

/// Get the characters of [sequence], each once, in the order the shots name them, followed by the
/// characters only a note names ([notes], whose names [nameOfRole] answers).
List<OcptOnSetContinuityCharacter> ocptOnSetSequenceCharacters({
  required OcptSceneShotSequence sequence,
  required Iterable<OcptOnSetNote> notes,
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

  for (final note in notes) {
    final roleId = note.roleId;
    final name = roleId == null ? null : nameOfRole(roleId);
    if (roleId != null && name != null && seen.add(roleId)) {
      characters.add((roleId: roleId, name: name));
    }
  }

  return characters;
}

/// Group [notes] by topic, in the order of the topics, the notes of a topic in the order given.
/// When [roleId] is not null only the notes naming that character stay. A topic with no note is
/// left out.
List<OcptOnSetContinuityGroup> ocptOnSetContinuityGroups({
  required Iterable<OcptOnSetNote> notes,
  String? roleId,
}) {
  final groups = <OcptOnSetContinuityGroup>[];
  for (final topic in OcptOnSetTopic.values) {
    final ofTopic = [
      for (final note in notes)
        if (note.topic == topic && (roleId == null || note.roleId == roleId)) note,
    ];
    if (ofTopic.isNotEmpty) {
      groups.add(OcptOnSetContinuityGroup(topic: topic, notes: ofTopic));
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
