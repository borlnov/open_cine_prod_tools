// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why the last try of a transfer of the file of an owned asset failed, as
/// `asset_blob_transfers.failure` keeps it by name.
enum OcptAssetTransferFailure {
  /// The relay does not hold the blob (yet): another device may still upload it.
  unknownBlob,

  /// The relay refused the file as over its cap for one blob.
  payloadTooLarge,

  /// The relay refused the file as past the project's room for blobs.
  quotaExceeded,

  /// The transport could not be reached.
  unreachable,

  /// The relay answered with a sync error.
  rejected,

  /// What was downloaded does not hash to the digest asked for, and was not kept.
  digestMismatch,

  /// What was downloaded could not be written on this device, as on a full disk.
  notWritten,
}
