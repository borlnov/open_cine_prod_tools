// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// A role of the project that can wear a microphone: its id and the name shown on its chip.
class OcptMicWearer extends Equatable {
  /// The id of the role.
  final String roleId;

  /// The name of the role, as it reads on the chip and in the suggested microphone name.
  final String name;

  /// Class constructor
  const OcptMicWearer({required this.roleId, required this.name});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMicWearer(roleId: $roleId, name: $name)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [roleId, name];
}
