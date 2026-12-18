// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a planned sound-only take is a recording of: a stable, language-neutral code rather than a
/// ready-to-display string, stored in `shots.soundOnlyKind` and worded at render time.
enum OcptSoundOnlyKind {
  /// Lines replayed by the cast with no camera running (*texte*).
  wildLines,

  /// The atmosphere of a place: a village, a station, a forest (*ambiance*).
  ambience,

  /// The background sound of a location kept for the sound editor's continuity (*silence du
  /// décor*).
  roomTone,

  /// A single sound effect: a door, a train leaving (*bruit*).
  effect,
}
