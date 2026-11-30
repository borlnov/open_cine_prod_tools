// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How `OcptConflictService.resolve` ended, when the database did not fail.
enum OcptConflictResolveOutcome {
  /// The decision was written, and the text changed as it required.
  resolved,

  /// The decision was written, but the passage that stayed could not be found in the text any
  /// more, so a result composed by hand was only recorded, and the text left as it is.
  resolvedWithoutPlacing,

  /// Nothing was written: the version set aside could not be put back, for the passage that
  /// stayed cannot be found in the text any more.
  passageNotFound,

  /// Nothing was written: the card has no live row left, or the decision is not one the card
  /// offers.
  nothingToResolve,

  /// Nothing was written: the card was decided or reopened since it was shown, and the person is
  /// shown it again as it stands.
  changed,

  /// Nothing was written: the row cannot be restored on its own, a row it belongs to being deleted
  /// by another deletion than the one that took it.
  parentStillDeleted,

  /// Nothing was written: the value to put names a row that is deleted, or that this replica does
  /// not hold.
  referenceDeleted,

  /// Nothing was written: the project is a read-only preview.
  readOnly,

  /// Nothing was written: the object was deleted since, and a deleted object takes no value back.
  rowDeleted,
}
