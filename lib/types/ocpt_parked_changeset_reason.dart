// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why a received changeset is parked instead of applied (`sync_parked_changesets`).
enum OcptParkedChangesetReason {
  /// A row of the changeset names another one this replica does not hold yet: the changeset that
  /// carries it has not arrived, or sits parked itself.
  missingDependency,

  /// The changeset names a table or a column this replica does not know: its sender runs a more
  /// recent build.
  newerPeer,

  /// The changeset follows an older format than this replica reads, and could not be applied: its
  /// sender runs an older build.
  olderPeer,

  /// The payload of the changeset cannot be read at all.
  unreadable,
}
