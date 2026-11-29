// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a row of `sync_conflicts` records that two replicas did differently.
enum OcptSyncConflictKind {
  /// Both replicas changed the same passage of a screenplay: the losing side's lines.
  screenplayHunk,

  /// Two screenplay texts with no common ancestor were merged: the whole text of the losing side.
  screenplayFullText,

  /// Both replicas wrote the same long text column of the same row: the losing value, which
  /// someone has to decide on.
  fieldOverwritten,

  /// One replica edited a row the other one deleted.
  editVersusDelete,

  /// Both replicas wrote the same short column of the same row, or a project version restore
  /// overwrote an edit: the losing value, told in the journal of what was overwritten
  /// automatically. It needs no decision to leave the journal, and the value can be taken back.
  fieldJournal,
}
