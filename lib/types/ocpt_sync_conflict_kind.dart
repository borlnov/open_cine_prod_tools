// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a row of `sync_conflicts` records that two replicas did differently.
enum OcptSyncConflictKind {
  /// Both replicas changed the same passage of a screenplay: the losing side's lines.
  screenplayHunk,

  /// Two screenplay texts with no common ancestor were merged: the whole text of the losing side.
  screenplayFullText,

  /// Both replicas wrote the same column of the same row: the losing value.
  fieldOverwritten,

  /// One replica edited a row the other one deleted.
  editVersusDelete,
}
