// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How the import of a picture picked for a storyboard panel or a floor plan underlay came out.
enum OcptPictureImportStatus {
  /// The copy of the picture and its row were written.
  done,

  /// Nothing was written, and nothing is to be said: the project was closed or changed, or what
  /// was to hold the picture was deleted, while the picture was reduced.
  dropped,

  /// The file picked could not be read as a picture, so nothing was written.
  unreadable,

  /// The write failed.
  writeFailed,
}
