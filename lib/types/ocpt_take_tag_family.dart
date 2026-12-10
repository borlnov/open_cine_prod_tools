// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The family a note on a take belongs to: stored in `take_tags.family`, and worded at render time.
///
/// The order is the order the notes sheet lists the families in, and the one a tie between two
/// equally used tags is settled by.
enum OcptTakeTagFamily {
  /// What the picture shows: a blur, a boom in the frame.
  image,

  /// What the sound recorded: a plane, a rustle on a microphone.
  sound,

  /// How the actors played.
  acting,

  /// What was said, against the screenplay.
  dialogue,

  /// What must match the neighbouring shots.
  continuity,

  /// How the take was made: a false start, an incomplete take.
  form,

  /// What the director said of the take.
  directing,

  /// A note typed outside every other family.
  other,
}
