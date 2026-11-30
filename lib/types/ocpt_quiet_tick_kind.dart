// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What the writes stamped with one version were, when no person edited.
enum OcptQuietTickKind {
  /// The restore of a project version: its writes are told in the journal and never raise a card.
  restore,

  /// A write the engine made for itself while applying a changeset (what is derived from a text,
  /// a conflict row, a scrub): it never raises anything.
  engine,

  /// The writes of an ordinary save of a screenplay's text: the scenes, the cast, the coverage and
  /// the tags it derives. They are the text's matter, which its own conflict tells, and never work
  /// done inside something somebody deleted.
  derived,
}
