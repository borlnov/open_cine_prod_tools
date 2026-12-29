// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// What a production export is limited to.
class OcptProductionExportOptions extends Equatable {
  /// The id of the person whose tasks are exported, or null for everyone's.
  final String? personId;

  /// Whether the finished tasks are exported.
  final bool includeDone;

  /// Class constructor
  const OcptProductionExportOptions({this.personId, this.includeDone = true});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptProductionExportOptions(onePerson: ${personId != null}, includeDone: $includeDone)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [personId, includeDone];
}
