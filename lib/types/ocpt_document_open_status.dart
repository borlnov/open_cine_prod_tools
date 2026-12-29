// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What came of handing the file of a document to the system.
enum OcptDocumentOpenStatus {
  /// The system took the file.
  opened,

  /// The file is not there, is of a type the app does not open, or the system took it not.
  failed,
}
