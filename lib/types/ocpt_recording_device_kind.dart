// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a recording device records: stored in `recording_devices.kind`, and worded at render time.
enum OcptRecordingDeviceKind {
  /// A camera, which records the picture.
  camera,

  /// A sound recorder, which records the sound apart from the picture.
  soundRecorder,
}
