// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a take records: stored in `takes.kind`, and worded at render time.
enum OcptTakeKind {
  /// A take of a shot, with the picture and, unless it is without sound, the sound.
  picture,

  /// A recording with no camera: a take of a planned sound-only shot, or a sound-only recording
  /// improvised on set.
  soundOnly,
}
