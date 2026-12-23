// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';

/// A microphone of a sound recorder, as the on-set mode reads it.
class OcptRecordingInput extends Equatable {
  /// The deterministic id of the microphone.
  final String id;

  /// The id of the recorder the microphone belongs to.
  final String deviceId;

  /// The name of the microphone as the crew calls it: "Boom", "HF Marc".
  final String label;

  /// What the microphone is.
  final OcptMicKind kind;

  /// The id of the role wearing the microphone, or null when nobody does.
  final String? roleId;

  /// The fractional key ordering the microphone among the recorder's.
  final String sortKey;

  /// Class constructor
  const OcptRecordingInput({
    required this.id,
    required this.deviceId,
    required this.label,
    required this.kind,
    required this.roleId,
    required this.sortKey,
  });

  /// Build an [OcptRecordingInput] from its stored [row].
  factory OcptRecordingInput.fromRow(OcptRecordingInputRow row) => OcptRecordingInput(
    id: row.id,
    deviceId: row.deviceId,
    label: row.label,
    kind: row.kind,
    roleId: row.roleId,
    sortKey: row.sortKey,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptRecordingInput(id: $id, deviceId: $deviceId, label: $label)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, deviceId, label, kind, roleId, sortKey];
}
