// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a decision about a conflict of `sync_conflicts` was.
enum OcptConflictChoice {
  /// The version that stayed in the text was kept as it is.
  keep,

  /// The version that was set aside replaced the one in the text.
  takeOther,

  /// Someone composed the result by hand.
  edit,

  /// A row one replica deleted while the other edited it was brought back.
  restore,

  /// A row one replica deleted while the other edited it was left deleted.
  leaveDeleted,
}
