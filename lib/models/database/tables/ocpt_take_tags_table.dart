// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_take_tag_family_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_recording_devices_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_recording_inputs_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_roles_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_takes_table.dart';

/// A note on a take, one row per tag: schema version 7's addition.
///
/// A take's note **is** the sequence of its tags. A tag is never edited, it is taken off and
/// another is put on, which is why every column but the tombstone is ignored by the conflict
/// policy: two devices that tag the same take write two rows, so nothing ever meets.
///
/// A tag's [id] is **deterministic** (`ocptDeterministicLinkId` over the table, the take, the key,
/// the role, the device and the input; an absent one counts as the empty text): the key is the
/// [phraseKey] of a seeded phrase, or the typed [label] trimmed and lower-cased. Two devices that
/// put the same tag on the same take write the same row, and putting it back after the cross
/// revives that row. A take owns its tags: deleting it buries them.
///
/// A seeded phrase is stored by its key, never by its words, so a device in English and one in
/// French read the same tag, each in its own language.
@DataClassName('OcptTakeTagRow')
class OcptTakeTagsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptTakeTagsTable}
  @override
  String get tableName => 'take_tags';

  /// Get the deterministic, unique id of this tag — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get the take this tag is on.
  TextColumn get takeId => text().references(OcptTakesTable, #id)();

  /// Get the key of the seeded phrase this tag is, or the empty text for a typed tag.
  TextColumn get phraseKey => text().withDefault(const Constant(''))();

  /// Get the text of a typed tag, as typed, or the empty text for a seeded phrase.
  TextColumn get label => text().withDefault(const Constant(''))();

  /// Get the family of this tag.
  // The stored literal below must match `OcptTakeTagFamily.other.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get family =>
      text().map(const OcptTakeTagFamilyConverter()).withDefault(const Constant('other'))();

  /// Get the character this tag is about, or null when it names none.
  TextColumn get roleId => text().nullable().references(OcptRolesTable, #id)();

  /// Get the camera this tag is about, or null when it names none.
  TextColumn get deviceId => text().nullable().references(OcptRecordingDevicesTable, #id)();

  /// Get the microphone this tag is about, or null when it names none.
  TextColumn get inputId => text().nullable().references(OcptRecordingInputsTable, #id)();

  /// Get when the tag was put on the take.
  DateTimeColumn get createdAt => dateTime()();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
