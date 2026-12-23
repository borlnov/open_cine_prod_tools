// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// A location of the project, as a sound-only take can be attached to it.
class OcptOnSetLocationRef extends Equatable {
  /// The id of the location.
  final String id;

  /// The name of the location.
  final String name;

  /// Class constructor
  const OcptOnSetLocationRef({required this.id, required this.name});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, name];
}

/// A set of the project, as a sound-only take can be attached to it.
class OcptOnSetSetRef extends Equatable {
  /// The id of the set.
  final String id;

  /// The id of the location the set belongs to.
  final String locationId;

  /// The name of the set.
  final String name;

  /// Class constructor
  const OcptOnSetSetRef({required this.id, required this.locationId, required this.name});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, locationId, name];
}

/// The locations and the sets of the project, which the on-set mode offers to attach a sound to.
class OcptOnSetPlaces extends Equatable {
  /// A project with no location.
  static const empty = OcptOnSetPlaces(locations: [], sets: []);

  /// The live locations, in the order of the Resources.
  final List<OcptOnSetLocationRef> locations;

  /// The live sets, in the order of the Resources.
  final List<OcptOnSetSetRef> sets;

  /// Class constructor
  const OcptOnSetPlaces({required this.locations, required this.sets});

  /// Get the name of the location [locationId], or null when it is none or is gone.
  String? locationNameOf(String? locationId) {
    for (final location in locations) {
      if (location.id == locationId) {
        return location.name;
      }
    }

    return null;
  }

  /// Get the name of the set [setId], or null when it is none or is gone.
  String? setNameOf(String? setId) {
    for (final set in sets) {
      if (set.id == setId) {
        return set.name;
      }
    }

    return null;
  }

  /// Get the sets of the location [locationId], in order.
  List<OcptOnSetSetRef> setsOf(String locationId) => [
    for (final set in sets)
      if (set.locationId == locationId) set,
  ];

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptOnSetPlaces(locations: ${locations.length}, sets: ${sets.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [locations, sets];
}
