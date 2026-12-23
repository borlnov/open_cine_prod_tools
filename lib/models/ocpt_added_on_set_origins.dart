// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// Who added each shot that is still marked as added on set: the device id of its author, by the
/// shot's id, and the id of the device reading it.
class OcptAddedOnSetOrigins extends Equatable {
  /// What the mode holds before it has read anything.
  static const empty = OcptAddedOnSetOrigins(ownDeviceId: '', deviceIdByShotId: {});

  /// The id of the device reading the origins.
  final String ownDeviceId;

  /// The id of the device that added each shot, keyed by the shot's id.
  final Map<String, String> deviceIdByShotId;

  /// Get the ids of the shots another device added.
  Iterable<String> get shotIdsOfOthers => [
    for (final entry in deviceIdByShotId.entries)
      if (entry.value != ownDeviceId) entry.key,
  ];

  /// Class constructor
  const OcptAddedOnSetOrigins({required this.ownDeviceId, required this.deviceIdByShotId});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptAddedOnSetOrigins(ownDeviceId: $ownDeviceId, shots: $deviceIdByShotId)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [ownDeviceId, deviceIdByShotId];
}
