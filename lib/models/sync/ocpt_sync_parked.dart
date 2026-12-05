// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';

/// The changesets this replica received and could not apply yet, as the sync status reports them:
/// how many wait, and the reason most of them wait for.
///
/// Part of `OcptSyncStatus`, so the status bar's indicator shows it without any plumbing of its
/// own; the engine side of it is `OcptChangesetService.parkedSummary`.
class OcptSyncParked extends Equatable {
  /// Nothing waits.
  static const none = OcptSyncParked(count: 0);

  /// How many changesets wait.
  final int count;

  /// The reason most of them wait for, or null when none waits.
  final OcptParkedChangesetReason? dominantReason;

  /// Tell whether any changeset waits.
  bool get isWaiting => count > 0;

  /// Class constructor
  const OcptSyncParked({required this.count, this.dominantReason});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptSyncParked(count: $count, dominantReason: $dominantReason)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [count, dominantReason];
}
