// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How a project file is shared, as a read-only look at the file itself says.
enum OcptProjectSharing {
  /// The project is not paired with any relay.
  none,

  /// This computer is the project's relay (`Host on this machine`): the project is paired with the
  /// loopback relay this app serves, and the relay's own store sits beside the project file.
  hosted,

  /// The project is paired with a relay this device does not host: a project joined from another
  /// device, or shared through a remote relay.
  synced,
}
