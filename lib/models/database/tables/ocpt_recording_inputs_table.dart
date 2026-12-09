// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_mic_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_recording_devices_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_roles_table.dart';

/// A microphone of a sound recorder: schema version 7's addition.
///
/// An input's [id] is **deterministic** (`ocptDeterministicLinkId` over the table, the recorder and
/// the ordinal of the input among the recorder's): two devices of the crew that each declare "the
/// first microphone" of the same recorder write the same row. A recorder owns its inputs.
///
/// Nothing is stored per take and per microphone: the opinion stays the recorder's, and an input
/// only says what the recorder listens with, once, for every take.
@DataClassName('OcptRecordingInputRow')
class OcptRecordingInputsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptRecordingInputsTable}
  @override
  String get tableName => 'recording_inputs';

  /// Get the deterministic, unique id of this input — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get the recorder this microphone belongs to.
  TextColumn get deviceId => text().references(OcptRecordingDevicesTable, #id)();

  /// Get the name of this microphone, as the crew calls it: "Boom", "HF Marc".
  TextColumn get label => text().withDefault(const Constant(''))();

  /// Get what this microphone is.
  // The stored literal below must match `OcptMicKind.other.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get kind =>
      text().map(const OcptMicKindConverter()).withDefault(const Constant('other'))();

  /// Get the role that wears this microphone, or null when nobody does.
  TextColumn get roleId => text().nullable().references(OcptRolesTable, #id)();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
