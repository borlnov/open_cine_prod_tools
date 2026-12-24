// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// What was chosen in the dialog asking for the camera body of a line.
sealed class OcptOnSetCameraBodyChoice extends Equatable {
  /// Class constructor
  const OcptOnSetCameraBodyChoice();
}

/// The choice of an element already in the catalogue, or of no body at all.
class OcptOnSetCameraBodyPicked extends OcptOnSetCameraBodyChoice {
  /// The id of the element that is the body, or null for none.
  final String? elementId;

  /// Class constructor
  const OcptOnSetCameraBodyPicked({required this.elementId});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptOnSetCameraBodyPicked(elementId: $elementId)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [elementId];
}

/// The choice of a name typed for a body the dialog did not list.
class OcptOnSetCameraBodyNamed extends OcptOnSetCameraBodyChoice {
  /// The name typed, never empty.
  final String name;

  /// Class constructor
  const OcptOnSetCameraBodyNamed({required this.name});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptOnSetCameraBodyNamed(name: $name)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [name];
}
