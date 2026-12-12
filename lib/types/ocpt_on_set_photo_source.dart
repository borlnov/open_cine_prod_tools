// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Where the picture of an on-set photo comes from.
enum OcptOnSetPhotoSource {
  /// The camera of the phone or the tablet.
  camera,

  /// The gallery of the phone or the tablet.
  gallery,

  /// A file chosen with the file chooser of a desktop.
  file,
}
