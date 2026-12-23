// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The short sheet the sheet of the devices of a take shows in place of its cards, if any.
enum OcptOnSetMediaSubSheet {
  /// No short sheet: the cards show.
  none,

  /// Ask what kind of device to add to the take: a camera or a sound recorder.
  addDevice,

  /// Add a camera to the take: one the project already knows, or a new one.
  addCamera,

  /// Add a sound recorder to the take: one the project already knows, or a new one.
  addRecorder,

  /// Choose how a device names its files: in sequence, or after the slate.
  numbering,

  /// List the microphones of a sound recorder.
  microphones,

  /// Edit a microphone of a sound recorder, or declare a new one.
  microphone,

  /// Rename a device.
  rename,

  /// Open a new reel for a camera, or a new folder for a sound recorder.
  newReel,

  /// Ask whether a corrected number carries the lines that follow along.
  shift,
}
