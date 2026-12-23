// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_mic_wearer.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_input.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// What the on-set mode knows of the recording devices: the devices, the microphones of the
/// recorders, their reels and what each recorded of each take.
class OcptOnSetMedia extends Equatable {
  /// A project with no device yet.
  static const empty = OcptOnSetMedia(devices: [], loads: [], lines: []);

  /// The live devices, in the order the crew sees them.
  final List<OcptRecordingDevice> devices;

  /// The live reels of every device.
  final List<OcptMediaLoad> loads;

  /// Every live line of every live take.
  final List<OcptTakeMedia> lines;

  /// The live microphones of every recorder, in the order of their tracks.
  final List<OcptRecordingInput> inputs;

  /// The live roles of the project, which a lavalier microphone may be worn by.
  final List<OcptMicWearer> wearers;

  /// The live physical cards of the crew, in the order they were declared.
  final List<OcptMediaCard> cards;

  /// Whether the crew notes the offload of its cards in the application: off until it says so.
  final bool tracksMediaOffload;

  /// The ids of the devices that were deleted: the id of a device is never given again, so a device
  /// declared with the next ordinal skips them.
  final Set<String> deletedDeviceIds;

  /// Class constructor
  const OcptOnSetMedia({
    required this.devices,
    required this.loads,
    required this.lines,
    this.inputs = const [],
    this.wearers = const [],
    this.cards = const [],
    this.tracksMediaOffload = false,
    this.deletedDeviceIds = const {},
  });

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

  /// Get the microphones of the recorder [deviceId], in the order of its tracks.
  List<OcptRecordingInput> inputsOf(String deviceId) => [
    for (final input in inputs)
      if (input.deviceId == deviceId) input,
  ];

  /// Get the cameras that have a line on the take [takeId], in the order of the devices.
  List<OcptRecordingDevice> camerasOf(String takeId) => [
    for (final line in linesOf(takeId))
      if (deviceOf(line.deviceId) case final device?
          when device.kind == OcptRecordingDeviceKind.camera)
        device,
  ];

  /// Get the microphones of the sound recorders that have a line on the take [takeId].
  List<OcptRecordingInput> microphonesOf(String takeId) => [
    for (final line in linesOf(takeId))
      if (deviceOf(line.deviceId) case final device?
          when device.kind == OcptRecordingDeviceKind.soundRecorder)
        ...inputsOf(device.id),
  ];

  /// Get the name of the microphone [inputId], or null when none is named or it is gone.
  String? inputLabelOf(String? inputId) {
    for (final input in inputs) {
      if (input.id == inputId) {
        return input.label;
      }
    }

    return null;
  }

  /// Get the name of the role [roleId], or null when it is none or is gone.
  String? wearerNameOf(String? roleId) {
    for (final wearer in wearers) {
      if (wearer.roleId == roleId) {
        return wearer.name;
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

  /// Get the card [cardId], or null when none is named or it is gone.
  OcptMediaCard? cardOf(String? cardId) {
    if (cardId == null) {
      return null;
    }
    for (final card in cards) {
      if (card.id == cardId) {
        return card;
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
      "OcptOnSetMedia(devices: ${devices.length}, loads: ${loads.length}, lines: ${lines.length}, "
      "inputs: ${inputs.length}, cards: ${cards.length}, "
      "tracksMediaOffload: $tracksMediaOffload)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    devices,
    loads,
    lines,
    inputs,
    wearers,
    cards,
    tracksMediaOffload,
    deletedDeviceIds,
  ];
}
