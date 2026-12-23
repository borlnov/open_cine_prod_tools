// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What a device shows of an owned asset whose files travel through a relay: the state of the
/// thumbnail and of the image on this device, and of the image's way to the relay.
enum OcptAssetTransferState {
  /// The image and the thumbnail are on this device, and the relay holds the image.
  onDevice,

  /// The thumbnail is on this device and the image is not: it is downloaded ahead or on demand.
  thumbnailOnly,

  /// The thumbnail is not on this device yet: it is on its way, and the relay may not hold it yet.
  thumbnailPending,

  /// The files are on this device and the image has not reached the relay yet.
  waitingToUpload,

  /// The relay does not hold the thumbnail, though it was asked more than once: the device that
  /// added the photo has not sent it.
  notOnRelay,

  /// Nothing travels: the project is not shared, or the relay carries no photos. What is on the
  /// device is shown as it is, and what is not is missing.
  notShared,
}
