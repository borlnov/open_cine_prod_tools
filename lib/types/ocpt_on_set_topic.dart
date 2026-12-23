// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a continuity note is about: stored in `on_set_notes.topic`, and worded at render time.
///
/// The order is the order the continuity view lists its groups in.
enum OcptOnSetTopic {
  /// What must match from one shot to the next, in general.
  continuity,

  /// What a character wears.
  costume,

  /// A character's hair and make-up.
  hairMakeUp,

  /// What a character holds or handles.
  props,

  /// What dresses the set.
  setDressing,

  /// The axis of the action and where the characters look.
  axis,

  /// What is said, against the screenplay.
  dialogue,

  /// What the editor must know.
  editing,
}
