// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why the help of a mode is asked to open.
enum OcptModeHelpCause {
  /// The mode was just opened on this device and had never shown its help.
  automatic,

  /// The person asked for it from the `⋮` menu of the workspace.
  manual,
}
