// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why a join ended on a failure: what the Rejoindre screen's own overlay words, in plain terms,
/// with what the person can do about it.
enum OcptJoinFailure {
  /// The device sharing the project did not answer, or too slowly, even after trying again.
  unreachable,

  /// The relay refused the invite: it expired or was revoked.
  rejected,

  /// The relay holds nothing yet: whoever shares the project must open it once for it to be
  /// published.
  emptyRelay,

  /// The snapshot received is damaged, incomplete or carries no pairing.
  snapshotUnreadable,

  /// The project was retrieved but could not be opened.
  openFailed,

  /// The system's secure storage cannot keep the project's token.
  secureStorageUnavailable,

  /// This device could not record that it joined the project.
  notRecorded,

  /// Something none of the others covers stopped the join.
  unexpected,
}
