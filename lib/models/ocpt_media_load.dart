// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// A reel of a recording device, as the on-set mode reads it.
class OcptMediaLoad extends Equatable {
  /// The deterministic id of the reel.
  final String id;

  /// The id of the device the reel belongs to.
  final String deviceId;

  /// The label of the reel as the files of its device carry it: "A003".
  final String label;

  /// When the medium entered the device.
  final DateTime mountedAt;

  /// Class constructor
  const OcptMediaLoad({
    required this.id,
    required this.deviceId,
    required this.label,
    required this.mountedAt,
  });

  /// Build an [OcptMediaLoad] from its stored [row].
  factory OcptMediaLoad.fromRow(OcptMediaLoadRow row) =>
      OcptMediaLoad(id: row.id, deviceId: row.deviceId, label: row.label, mountedAt: row.mountedAt);

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMediaLoad(id: $id, deviceId: $deviceId, label: $label)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, deviceId, label, mountedAt];
}
