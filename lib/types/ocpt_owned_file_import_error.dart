// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why a file the user picked was not copied into the project.
enum OcptOwnedFileImportError {
  /// The file is not a picture the app can read.
  imageUnreadable,

  /// The document could not be read.
  documentUnreadable,

  /// The document weighs more than the project takes.
  documentTooLarge,

  /// The document is of a type the project takes none of.
  documentRefused,

  /// The project the file was picked for was closed, or one of its versions previewed, while the
  /// file was read.
  projectNotOpen,
}
