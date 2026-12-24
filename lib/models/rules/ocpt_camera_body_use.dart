// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// What an element has done on set as the body of a camera.
class OcptCameraBodyUse extends Equatable {
  /// The labels of the cameras the element is the body of now, in the order of the devices.
  final List<String> cameraLabels;

  /// The labels of the reels the element recorded, in the order it first recorded on each.
  final List<String> reelLabels;

  /// Class constructor
  const OcptCameraBodyUse({required this.cameraLabels, required this.reelLabels});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptCameraBodyUse(cameraLabels: $cameraLabels, reelLabels: $reelLabels)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [cameraLabels, reelLabels];
}

/// Get what each element of [elements] has done as the body of a camera, by element id. An element
/// with nothing to say has no entry.
///
/// [devices], [loads], [lines] and [takes] are the live ones of the project: a line of a take that
/// is not among [takes], or of a device that is not a camera of [devices], does not count. An
/// element is in service on a camera when it is the body of the last line of that camera, in the
/// order of [ocptTakeComesBefore], and it has not been returned.
Map<String, OcptCameraBodyUse> ocptCameraBodyUsesOf({
  required Iterable<OcptElement> elements,
  required Iterable<OcptRecordingDevice> devices,
  required Iterable<OcptMediaLoad> loads,
  required Iterable<OcptTakeMedia> lines,
  required Iterable<OcptTake> takes,
}) {
  final recordedAt = {for (final take in takes) take.id: take.recordedAt};
  final cameras = [
    for (final device in devices)
      if (device.kind == OcptRecordingDeviceKind.camera) device,
  ];
  final cameraIds = {for (final camera in cameras) camera.id};
  DateTime recordedAtOf(String takeId) => recordedAt[takeId]!;
  final ordered =
      [
        for (final line in lines)
          if (recordedAt.containsKey(line.takeId) && cameraIds.contains(line.deviceId)) line,
      ]..sort((a, b) {
        if (a.takeId == b.takeId) {
          return a.deviceId.compareTo(b.deviceId);
        }

        return ocptTakeComesBefore(a.takeId, b.takeId, recordedAtOf) ? -1 : 1;
      });

  // The lines being in the order of their takes, the last one written for a camera wins.
  final lastBodyByCamera = {for (final line in ordered) line.deviceId: line.elementId};
  final reelLabelById = {for (final load in loads) load.id: load.label};
  final reelsByElement = <String, Set<String>>{};
  for (final line in ordered) {
    final elementId = line.elementId;
    final reel = reelLabelById[line.loadId];
    if (elementId != null && reel != null) {
      (reelsByElement[elementId] ??= {}).add(reel);
    }
  }

  final uses = <String, OcptCameraBodyUse>{};
  for (final element in elements) {
    final cameraLabels = [
      if (!element.isReturned)
        for (final camera in cameras)
          if (lastBodyByCamera[camera.id] == element.id) camera.label,
    ];
    final reelLabels = [...?reelsByElement[element.id]];
    if (cameraLabels.isNotEmpty || reelLabels.isNotEmpty) {
      uses[element.id] = OcptCameraBodyUse(cameraLabels: cameraLabels, reelLabels: reelLabels);
    }
  }

  return uses;
}
