// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What was decided about a conflict of `sync_conflicts`, as its resolution record stores it.
enum OcptConflictChoice {
  /// The version that stayed in the text was kept as it is.
  keep,

  /// The version that was set aside replaced the one in the text.
  takeOther,

  /// Someone composed the result by hand.
  edit,

  /// Two replicas decided differently without knowing of one another: the conflict is open again,
  /// and the record says what each of them chose.
  reopened,
}
