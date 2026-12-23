// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The one extra question the notes sheet asks before it puts a tag on a take, if any.
enum OcptOnSetTagQuestion {
  /// No question: the tag is put on the take at once.
  none,

  /// Which character the tag is about, for a note on the text.
  who,

  /// Which camera the tag is about, for a note on the picture, when the take has several.
  camera,

  /// Which microphone the tag is about, for a note on the sound, when the recorders have several.
  microphone,
}
