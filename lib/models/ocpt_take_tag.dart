// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

/// One note on a take, as the on-set mode reads it.
class OcptTakeTag extends Equatable {
  /// The deterministic id of the tag.
  final String id;

  /// The id of the take the tag is on.
  final String takeId;

  /// The key of the seeded phrase, or the empty text for a typed tag.
  final String phraseKey;

  /// The text of a typed tag, or the empty text for a seeded phrase.
  final String label;

  /// The family of the tag.
  final OcptTakeTagFamily family;

  /// The id of the character the tag is about, or null.
  final String? roleId;

  /// The id of the camera the tag is about, or null.
  final String? deviceId;

  /// The id of the microphone the tag is about, or null.
  final String? inputId;

  /// When the tag was put on the take.
  final DateTime createdAt;

  /// The fractional key ordering the tag among the take's.
  final String sortKey;

  /// Get what the tag says, without the take it is on or what it names.
  OcptTakeTagChoice get choice =>
      OcptTakeTagChoice(phraseKey: phraseKey, label: label, family: family);

  /// Get the key two tags of the same meaning share ([ocptTakeTagKey]).
  String get key => ocptTakeTagKey(phraseKey: phraseKey, label: label);

  /// Class constructor
  const OcptTakeTag({
    required this.id,
    required this.takeId,
    required this.phraseKey,
    required this.label,
    required this.family,
    required this.roleId,
    required this.deviceId,
    required this.inputId,
    required this.createdAt,
    required this.sortKey,
  });

  /// Build an [OcptTakeTag] from its stored [row].
  factory OcptTakeTag.fromRow(OcptTakeTagRow row) => OcptTakeTag(
    id: row.id,
    takeId: row.takeId,
    phraseKey: row.phraseKey,
    label: row.label,
    family: row.family,
    roleId: row.roleId,
    deviceId: row.deviceId,
    inputId: row.inputId,
    createdAt: row.createdAt,
    sortKey: row.sortKey,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptTakeTag(id: $id, takeId: $takeId, key: $key)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    takeId,
    phraseKey,
    label,
    family,
    roleId,
    deviceId,
    inputId,
    createdAt,
    sortKey,
  ];
}
