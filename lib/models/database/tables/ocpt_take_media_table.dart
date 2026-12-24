// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_take_verdict_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_elements_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_media_loads_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_recording_devices_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_takes_table.dart';

/// What a recording device recorded of a take, and what is thought of it: schema version 7's
/// addition.
///
/// A line's [id] is **deterministic** (`ocptDeterministicLinkId` over the table, the take and the
/// device): two devices of the crew that each give the camera A a line on the same take write the
/// same row. A take owns its lines: deleting it buries them.
///
/// [fileNumber] is the number of the file the device recorded ("C012" for a camera clip), written
/// with the label of the reel of [loadId] it reads "A003 C012". A number is **proposed** from the
/// device's previous line, then read aloud to the crew and [isVerified]. [verdict] is the opinion
/// on the device's file, and never the script supervisor's verdict on the take.
@DataClassName('OcptTakeMediaRow')
class OcptTakeMediaTable extends Table {
  /// {@macro open_cine_prod_tools.OcptTakeMediaTable}
  @override
  String get tableName => 'take_media';

  /// Get the deterministic, unique id of this line — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get the take this is a line of.
  TextColumn get takeId => text().references(OcptTakesTable, #id)();

  /// Get the device that recorded.
  TextColumn get deviceId => text().references(OcptRecordingDevicesTable, #id)();

  /// Get the reel the device recorded on, or null when it is not known.
  TextColumn get loadId => text().nullable().references(OcptMediaLoadsTable, #id)();

  /// Get the number of the file recorded: the clip of a camera.
  TextColumn get fileNumber => text().withDefault(const Constant(''))();

  /// Get the lens mounted on the camera for this take, or an empty text.
  TextColumn get lens => text().withDefault(const Constant(''))();

  /// Get the camera body the take was recorded with, or null when none is said.
  TextColumn get elementId => text().nullable().references(OcptElementsTable, #id)();

  /// Get whether the crew confirmed the number of the file.
  BoolColumn get isVerified => boolean().withDefault(const Constant(false))();

  /// Get the opinion on this device's file.
  // The stored literal below must match `OcptTakeVerdict.undecided.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get verdict =>
      text().map(const OcptTakeVerdictConverter()).withDefault(const Constant('undecided'))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
