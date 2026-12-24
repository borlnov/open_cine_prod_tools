// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Where the person wants an export to go, when the device lets them choose.
enum OcptExportDestination {
  /// Into a file or folder the person picks on the device.
  save,

  /// To another application, through the share sheet.
  share,
}
