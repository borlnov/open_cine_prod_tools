// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a microphone of a sound recorder is: stored in `recording_inputs.kind`, and worded at
/// render time.
enum OcptMicKind {
  /// A microphone held on a pole over the actors.
  boom,

  /// A lavalier microphone worn by one person and sent by radio (an "HF").
  lavalier,

  /// A fixed microphone planted in the set.
  plant,

  /// Any other microphone.
  other,
}
