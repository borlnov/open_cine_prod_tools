// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How a recording device names its next file: stored in `recording_devices.numbering`, and
/// worded at render time.
enum OcptFileNumbering {
  /// The device counts on from its last file: `C012` is followed by `C013`.
  sequential,

  /// The device names a file after the slate: the shot and the take.
  slate,
}
