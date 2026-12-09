// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';

/// What the on-set mode knows of the recording devices: the devices, their reels and what each
/// recorded of each take.
class OcptOnSetMedia extends Equatable {
  /// A project with no device yet.
  static const empty = OcptOnSetMedia(devices: [], loads: [], lines: []);

  /// The live devices, in the order the crew sees them.
  final List<OcptRecordingDevice> devices;

  /// The live reels of every device.
  final List<OcptMediaLoad> loads;

  /// Every live line of every live take.
  final List<OcptTakeMedia> lines;

  /// Class constructor
  const OcptOnSetMedia({required this.devices, required this.loads, required this.lines});

  /// Get the lines of the take [takeId], in the order of the devices.
  List<OcptTakeMedia> linesOf(String takeId) {
    final ofTake = lines.where((line) => line.takeId == takeId);
    final rank = {for (var index = 0; index < devices.length; index++) devices[index].id: index};

    return ofTake.toList()..sort(
      (a, b) => (rank[a.deviceId] ?? devices.length).compareTo(rank[b.deviceId] ?? devices.length),
    );
  }

  /// Get the line of the device [deviceId] on the take [takeId], or null when it has none.
  OcptTakeMedia? lineOf(String takeId, String deviceId) {
    for (final line in lines) {
      if (line.takeId == takeId && line.deviceId == deviceId) {
        return line;
      }
    }

    return null;
  }

  /// Get the device [deviceId], or null when it is gone.
  OcptRecordingDevice? deviceOf(String deviceId) {
    for (final device in devices) {
      if (device.id == deviceId) {
        return device;
      }
    }

    return null;
  }

  /// Get the reel [loadId], or null when none is named or it is gone.
  OcptMediaLoad? loadOf(String? loadId) {
    if (loadId == null) {
      return null;
    }
    for (final load in loads) {
      if (load.id == loadId) {
        return load;
      }
    }

    return null;
  }

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptOnSetMedia(devices: ${devices.length}, loads: ${loads.length}, lines: ${lines.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [devices, loads, lines];
}
