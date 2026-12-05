// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// What applying changesets from another replica touched in this replica's file: the tables that
/// had rows written, and the screenplays whose text or derived data were rewritten.
///
/// What the sync manager announces for the modes to reload on, and nothing a user reads.
class OcptAppliedChanges extends Equatable {
  /// No change at all.
  static const none = OcptAppliedChanges(tableNames: {}, screenplayIds: {});

  /// The SQL names of the tables that had rows written.
  final Set<String> tableNames;

  /// The ids of the screenplays whose derived data were recomputed, their text included when it
  /// changed.
  final Set<String> screenplayIds;

  /// Tell whether nothing was touched.
  bool get isEmpty => tableNames.isEmpty && screenplayIds.isEmpty;

  /// Create the changes touching [tableNames] and [screenplayIds].
  const OcptAppliedChanges({required this.tableNames, required this.screenplayIds});

  /// Get these changes together with [other]'s.
  OcptAppliedChanges merge(OcptAppliedChanges other) => OcptAppliedChanges(
    tableNames: {...tableNames, ...other.tableNames},
    screenplayIds: {...screenplayIds, ...other.screenplayIds},
  );

  /// Describe these changes for debugging and logging.
  @override
  String toString() => 'OcptAppliedChanges(tableNames: $tableNames, screenplayIds: $screenplayIds)';

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [tableNames, screenplayIds];
}
