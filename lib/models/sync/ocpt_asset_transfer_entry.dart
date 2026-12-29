// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';

/// What a device shows of the files of one owned asset.
class OcptAssetTransferEntry extends Equatable {
  /// The entry of an asset nothing is known of: the files are shown as they are on the device.
  static const unknown = OcptAssetTransferEntry(
    state: OcptAssetTransferState.notShared,
    isImageDownloading: false,
    isImageNotOnRelay: false,
    isThumbnailOnDevice: false,
    isImageOnDevice: false,
    deviceName: null,
  );

  /// Where the transfer of the files stands.
  final OcptAssetTransferState state;

  /// Whether the image is being downloaded right now.
  final bool isImageDownloading;

  /// Whether the relay was asked for the image and does not hold it.
  final bool isImageNotOnRelay;

  /// Whether the thumbnail file is on this device.
  final bool isThumbnailOnDevice;

  /// Whether the image file is on this device.
  final bool isImageOnDevice;

  /// Whether the image is not on this device while the project is paired with a relay whose
  /// transfers do not run: it is elsewhere rather than lost.
  final bool isImageElsewhere;

  /// The name of the device that added the asset when it is another one that has a name, or null:
  /// the device whose files the relay lacks.
  final String? deviceName;

  /// Class constructor
  const OcptAssetTransferEntry({
    required this.state,
    required this.isImageDownloading,
    required this.isImageNotOnRelay,
    required this.isThumbnailOnDevice,
    required this.isImageOnDevice,
    this.isImageElsewhere = false,
    required this.deviceName,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    state,
    isImageDownloading,
    isImageNotOnRelay,
    isThumbnailOnDevice,
    isImageOnDevice,
    isImageElsewhere,
    deviceName,
  ];
}

/// What a device shows of the files of every owned asset of a project, and whether the relay
/// carries them.
class OcptAssetTransferOverview extends Equatable {
  /// The overview of a project nothing travels for.
  static const none = OcptAssetTransferOverview(isRelayWithoutBlobs: false, entries: {});

  /// Whether the project is shared with a relay that does not carry files at all.
  final bool isRelayWithoutBlobs;

  /// The entry of each asset that has files to move, by asset id.
  final Map<String, OcptAssetTransferEntry> entries;

  /// Class constructor
  const OcptAssetTransferOverview({required this.isRelayWithoutBlobs, required this.entries});

  /// Get the entry of [assetId], or [OcptAssetTransferEntry.unknown] when it has none.
  OcptAssetTransferEntry entryOf(String assetId) =>
      entries[assetId] ?? OcptAssetTransferEntry.unknown;

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [isRelayWithoutBlobs, entries];
}
