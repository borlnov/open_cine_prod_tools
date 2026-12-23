// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why a picture was not kept as an on-set photo, for the view to say so.
enum OcptOnSetPhotoRejection {
  /// Nothing was refused.
  none,

  /// The platform could not give a picture (no permission, no camera, an unreadable file).
  pickFailed,

  /// What was given is not a picture, or does not come out as a JPEG once reduced.
  notAPicture,
}
