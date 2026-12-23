// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';

/// Decide what a device shows of the files of an owned asset.
///
/// Nothing travels when the project is not [isTransferring] (not shared, or shared through a relay
/// that carries no files): the files are shown as they are. Otherwise a thumbnail missing from the
/// device is [OcptAssetTransferState.thumbnailPending] until the relay has been asked for it over
/// and over and still lacks it ([isThumbnailNotOnRelay], then
/// [OcptAssetTransferState.notOnRelay]), an image missing is
/// [OcptAssetTransferState.thumbnailOnly], and both files are [OcptAssetTransferState.onDevice]
/// once the relay holds the image ([isImageOnRelay]) and
/// [OcptAssetTransferState.waitingToUpload] until then.
OcptAssetTransferState ocptAssetTransferStateOf({
  required bool isTransferring,
  required bool isThumbnailOnDevice,
  required bool isImageOnDevice,
  required bool isImageOnRelay,
  required bool isThumbnailNotOnRelay,
}) {
  if (!isTransferring) {
    return OcptAssetTransferState.notShared;
  }
  if (!isThumbnailOnDevice) {
    return isThumbnailNotOnRelay
        ? OcptAssetTransferState.notOnRelay
        : OcptAssetTransferState.thumbnailPending;
  }
  if (!isImageOnDevice) {
    return OcptAssetTransferState.thumbnailOnly;
  }

  return isImageOnRelay ? OcptAssetTransferState.onDevice : OcptAssetTransferState.waitingToUpload;
}
