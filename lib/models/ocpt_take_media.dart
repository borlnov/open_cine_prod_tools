// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// What a recording device recorded of a take, as the on-set mode reads it.
class OcptTakeMedia extends Equatable {
  /// The deterministic id of the line.
  final String id;

  /// The id of the take the line belongs to.
  final String takeId;

  /// The id of the device that recorded.
  final String deviceId;

  /// The id of the reel the device recorded on, or null when it is not known.
  final String? loadId;

  /// The number of the file recorded: the clip of a camera.
  final String fileNumber;

  /// The lens mounted for the take, or an empty text.
  final String lens;

  /// The id of the element that is the camera body of the take, or null when none is said.
  final String? elementId;

  /// Whether the crew confirmed the number of the file.
  final bool isVerified;

  /// The opinion on the device's file: never the script supervisor's verdict on the take.
  final OcptTakeVerdict verdict;

  /// Class constructor
  const OcptTakeMedia({
    required this.id,
    required this.takeId,
    required this.deviceId,
    required this.loadId,
    required this.fileNumber,
    required this.lens,
    required this.elementId,
    required this.isVerified,
    required this.verdict,
  });

  /// Build an [OcptTakeMedia] from its stored [row].
  factory OcptTakeMedia.fromRow(OcptTakeMediaRow row) => OcptTakeMedia(
    id: row.id,
    takeId: row.takeId,
    deviceId: row.deviceId,
    loadId: row.loadId,
    fileNumber: row.fileNumber,
    lens: row.lens,
    elementId: row.elementId,
    isVerified: row.isVerified,
    verdict: row.verdict,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptTakeMedia(takeId: $takeId, deviceId: $deviceId, fileNumber: $fileNumber)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    takeId,
    deviceId,
    loadId,
    fileNumber,
    lens,
    elementId,
    isVerified,
    verdict,
  ];
}
