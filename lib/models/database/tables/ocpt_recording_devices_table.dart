// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_file_numbering_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_recording_device_kind_converter.dart';

/// A device the crew records with, a camera or a sound recorder: schema version 7's addition.
///
/// A device's [id] is **deterministic** (`ocptDeterministicLinkId` over the table, its kind and its
/// ordinal among the devices of that kind): two devices of the crew that each declare "the first
/// camera" without seeing one another write the same row, and the per-column merge settles what
/// each typed. There is no setting to make beforehand: the first camera is born with the first take
/// of the project.
///
/// [label] is the short name the crew gives it ("A", "B"), which the screen puts after the word for
/// the kind ("Camera A"); it names a position on set, not a particular body.
@DataClassName('OcptRecordingDeviceRow')
class OcptRecordingDevicesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptRecordingDevicesTable}
  @override
  String get tableName => 'recording_devices';

  /// Get the deterministic, unique id of this device — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get what this device records.
  TextColumn get kind => text().map(const OcptRecordingDeviceKindConverter())();

  /// Get the short name of this device, as the crew calls it: "A", "B".
  TextColumn get label => text().withDefault(const Constant(''))();

  /// Get how this device numbers its next file.
  // The stored literal below must match `OcptFileNumbering.sequential.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get numbering =>
      text().map(const OcptFileNumberingConverter()).withDefault(const Constant('sequential'))();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
