// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_on_set_topic_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_roles_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scenes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shots_table.dart';

/// A continuity note written on set, one row per note: schema version 7's addition.
///
/// A note is about **a sequence or a shot, exactly one of the two** ([sceneId] and [shotId], the
/// other null): "the red scarf is knotted" holds for the whole sequence, "she lifts the cup on
/// 'sorry'" for one shot. Its [id] is a UUID, since two notes of the same words are two notes.
/// What the person edits afterwards (the [topic], the character, the [body]) is merged field by
/// field, the body as a long text. A shot owns its notes: deleting it buries them. A sequence or a
/// character that is gone under a note is read defensively, the note stays.
@DataClassName('OcptOnSetNoteRow')
class OcptOnSetNotesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptOnSetNotesTable}
  @override
  String get tableName => 'on_set_notes';

  /// Get the unique id of this note.
  TextColumn get id => text()();

  /// Get the sequence this note is about, or null when it is about a shot.
  TextColumn get sceneId => text().nullable().references(OcptScenesTable, #id)();

  /// Get the shot this note is about, or null when it is about a sequence.
  TextColumn get shotId => text().nullable().references(OcptShotsTable, #id)();

  /// Get what the note is about.
  // The stored literal below must match `OcptOnSetTopic.continuity.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get topic =>
      text().map(const OcptOnSetTopicConverter()).withDefault(const Constant('continuity'))();

  /// Get the character this note is about, or null when it names none.
  TextColumn get roleId => text().nullable().references(OcptRolesTable, #id)();

  /// Get the text of the note.
  TextColumn get body => text().withDefault(const Constant(''))();

  /// Get when the note was written.
  DateTimeColumn get createdAt => dateTime()();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
