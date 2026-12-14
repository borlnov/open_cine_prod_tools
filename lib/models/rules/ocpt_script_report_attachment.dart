// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// What a sound-only take is attached to, as the report names it.
class OcptScriptReportAttachment extends Equatable {
  /// The numbers of the sequences, in the order they were attached.
  final List<String> sceneNumbers;

  /// The code of the shot, as the screen words it, or null.
  final String? shotCode;

  /// The name of the location, or null.
  final String? locationName;

  /// The name of the set, or null.
  final String? setName;

  /// Tell whether the take is attached to nothing.
  bool get isEmpty =>
      sceneNumbers.isEmpty && shotCode == null && locationName == null && setName == null;

  /// Class constructor
  const OcptScriptReportAttachment({
    this.sceneNumbers = const [],
    this.shotCode,
    this.locationName,
    this.setName,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptScriptReportAttachment(scenes: $sceneNumbers, shot: $shotCode, location: "
      "$locationName, set: $setName)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sceneNumbers, shotCode, locationName, setName];
}
