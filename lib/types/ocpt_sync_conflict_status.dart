// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Where a row of `sync_conflicts` stands.
enum OcptSyncConflictStatus {
  /// Nobody has decided what to do with the losing side yet.
  open,

  /// Someone chose what to keep.
  resolved,
}
