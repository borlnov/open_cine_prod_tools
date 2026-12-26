// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What came of saving a file on the device.
enum OcptDeviceSaveStatus {
  /// The file was written where the person chose.
  saved,

  /// The person closed the system picker.
  cancelled,

  /// The system could not write the file.
  failed,
}
