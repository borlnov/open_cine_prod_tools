// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What asking the relay for the files awaited came to.
enum OcptAssetRelayAnswer {
  /// Nothing is awaited, so the relay was not asked.
  nothingAwaited,

  /// The relay may not be asked now, so that the ping is still to be answered.
  held,

  /// The relay holds none of the files it lacked.
  nothing,

  /// The relay holds a file it lacked.
  brought,

  /// The relay could not tell.
  failed,
}
