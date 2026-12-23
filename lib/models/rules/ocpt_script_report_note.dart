// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// A continuity note the report prints under a shot, or after the last shot of a sequence.
class OcptScriptReportNote extends Equatable {
  /// The topic of the note: dialogue, axis and eyelines, or editing.
  final OcptOnSetTopic topic;

  /// The text of the note.
  final String body;

  /// The name of the character the note is about, or null.
  final String? characterName;

  /// Whether the note is about a whole sequence rather than a shot.
  final bool isOfSequence;

  /// Class constructor
  const OcptScriptReportNote({
    required this.topic,
    required this.body,
    required this.characterName,
    required this.isOfSequence,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportNote(topic: ${topic.name}, ofSequence: $isOfSequence)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [topic, body, characterName, isOfSequence];
}
