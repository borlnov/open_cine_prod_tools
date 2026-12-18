// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// One continuity note, as the on-set mode reads it: about a sequence or about a shot.
class OcptOnSetNote extends Equatable {
  /// The id of the note.
  final String id;

  /// The id of the sequence the note is about, or null when it is about a shot.
  final String? sceneId;

  /// The id of the shot the note is about, or null when it is about a sequence.
  final String? shotId;

  /// What the note is about.
  final OcptOnSetTopic topic;

  /// The id of the character the note is about, or null.
  final String? roleId;

  /// The text of the note.
  final String body;

  /// When the note was written.
  final DateTime createdAt;

  /// The fractional key ordering the note among the others.
  final String sortKey;

  /// Tell whether the note is about a shot rather than a whole sequence.
  bool get isOfShot => shotId != null;

  /// Class constructor
  const OcptOnSetNote({
    required this.id,
    required this.sceneId,
    required this.shotId,
    required this.topic,
    required this.roleId,
    required this.body,
    required this.createdAt,
    required this.sortKey,
  });

  /// Build an [OcptOnSetNote] from its stored [row].
  factory OcptOnSetNote.fromRow(OcptOnSetNoteRow row) => OcptOnSetNote(
    id: row.id,
    sceneId: row.sceneId,
    shotId: row.shotId,
    topic: row.topic,
    roleId: row.roleId,
    body: row.body,
    createdAt: row.createdAt,
    sortKey: row.sortKey,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptOnSetNote(id: $id, sceneId: $sceneId, shotId: $shotId, topic: ${topic.name})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, sceneId, shotId, topic, roleId, body, createdAt, sortKey];
}
