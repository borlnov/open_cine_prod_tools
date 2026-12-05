// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How the merge of a screenplay's text from its revisions ended
/// (`OcptScreenplayMergeService.mergeScreenplay`).
enum OcptScreenplayMergeOutcome {
  /// The leaves of the history were already integrated, or the screenplay is not held: nothing
  /// was written.
  unchanged,

  /// A text was written, and everything derived from it with it.
  written,

  /// The text of a revision the merge needs cannot be rebuilt (a parent that has not arrived, a
  /// delta that does not apply): nothing was written, and the changeset that brought the revision
  /// is kept aside until what it waits for arrives.
  waiting,
}
