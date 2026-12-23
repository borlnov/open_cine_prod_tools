// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How asking the platform for a picture ended.
enum OcptOnSetPhotoPickStatus {
  /// A picture was chosen or taken.
  picked,

  /// The person backed out.
  cancelled,

  /// The platform could not give a picture (no permission, no camera, an unreadable file).
  failed,
}
