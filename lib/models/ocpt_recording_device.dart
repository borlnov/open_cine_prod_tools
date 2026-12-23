// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// A device the crew records with, as the on-set mode reads it.
class OcptRecordingDevice extends Equatable {
  /// The deterministic id of the device.
  final String id;

  /// What the device records.
  final OcptRecordingDeviceKind kind;

  /// The short name of the device as the crew calls it: "A".
  final String label;

  /// How the device numbers its next file.
  final OcptFileNumbering numbering;

  /// The fractional key ordering the device among the others.
  final String sortKey;

  /// Class constructor
  const OcptRecordingDevice({
    required this.id,
    required this.kind,
    required this.label,
    required this.numbering,
    required this.sortKey,
  });

  /// Build an [OcptRecordingDevice] from its stored [row].
  factory OcptRecordingDevice.fromRow(OcptRecordingDeviceRow row) => OcptRecordingDevice(
    id: row.id,
    kind: row.kind,
    label: row.label,
    numbering: row.numbering,
    sortKey: row.sortKey,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptRecordingDevice(id: $id, kind: $kind, label: $label)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, kind, label, numbering, sortKey];
}
