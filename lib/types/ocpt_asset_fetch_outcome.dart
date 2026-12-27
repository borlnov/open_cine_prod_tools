// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What the fetch of a file came to.
enum OcptAssetFetchOutcome {
  /// The file is now on this device.
  arrived,

  /// The relay does not hold it.
  absent,

  /// What the relay holds is not to be kept: it does not hash to its digest.
  refused,

  /// The relay could not be reached, or answered an error.
  unreachable,

  /// The file could not be written, as on a full disk.
  writeFailed,

  /// Nothing was settled: the transfers stopped, or there was nothing to do.
  dropped,
}
