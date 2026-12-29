// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a device shows of the file of a document or a receipt.
enum OcptDocumentFileState {
  /// The file is on this device.
  onDevice,

  /// The file is on this device, and the relay refused it as too large: no other device gets it.
  tooLargeForRelay,

  /// The file is not on this device and may be asked of the relay.
  elsewhere,

  /// The file is being downloaded, or waits for its turn.
  downloading,

  /// The relay was asked and does not hold the file (yet).
  notOnRelay,

  /// The last download did not work: no connection, or an error on the way.
  unreachable,

  /// The relay carries no files.
  relayWithoutFiles,

  /// The file came and could not be written on this device, as on a full disk.
  notWritten,

  /// The file is not on this device and nothing can bring it.
  missing,
}
