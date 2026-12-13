// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';

/// One photo of the continuity sheet: the path of its thumbnail on this device, the caption written
/// under it, where its files stand (`transfer`) and, for a photo the relay does not hold, the name
/// of the device that took it.
typedef OcptOnSetContinuityPhoto = ({
  String id,
  String caption,
  String thumbnailPath,
  OcptAssetTransferState transfer,
  String? deviceName,
});

/// The thumbnail of a continuity photo with its one-line caption under it, a square of the width it
/// is given.
///
/// What the tile shows follows `OcptOnSetContinuityPhoto.transfer`: the thumbnail, with an upward
/// arrow while the image waits to be sent; a grey tile with a cloud and "On its way" while the
/// thumbnail is not here yet, which a tap does nothing for; a grey crossed tile naming the device
/// that took the photo when the relay does not hold it, which a tap explains. A thumbnail missing
/// from this device with nothing coming is a normal state too: the tile is grey and says so, and no
/// error is reported.
class OcptOnSetPhotoTile extends StatelessWidget {
  /// The photo.
  final OcptOnSetContinuityPhoto photo;

  /// Called with the id of the photo when the tile is tapped, or null to make it plain.
  final ValueChanged<String>? onTapped;

  /// Whether the caption is written under the thumbnail: false for a strip with no room for it.
  final bool hasCaption;

  /// Class constructor
  const OcptOnSetPhotoTile({
    super.key,
    required this.photo,
    required this.onTapped,
    this.hasCaption = true,
  });

  /// Build the tile as a [Column]: the square thumbnail, then the caption.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final grey = theme.colorScheme.onSurfaceVariant;
    final state = photo.transfer;
    final isPending = state == OcptAssetTransferState.thumbnailPending;
    final isNotOnRelay = state == OcptAssetTransferState.notOnRelay;
    final deviceName = photo.deviceName;
    final unavailableCaption = isPending
        ? tr.onSetPhotoOnItsWay
        : (deviceName == null ? tr.onSetPhotoOnAnotherDevice : tr.onSetPhotoOnDeviceOf(deviceName));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Material(
              color: theme.colorScheme.surfaceContainerHighest,
              child: InkWell(
                onTap: isPending
                    ? null
                    : (isNotOnRelay
                          ? () => ocptShowNotice(
                              context,
                              tr.onSetPhotoNotOnRelayExplain,
                              isError: false,
                            )
                          : (onTapped == null ? null : () => onTapped!(photo.id))),
                child: isPending || isNotOnRelay
                    ? Center(
                        child: Icon(
                          isPending ? Icons.cloud_download_outlined : Icons.cloud_off_outlined,
                          color: grey,
                        ),
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(
                            File(photo.thumbnailPath),
                            fit: BoxFit.cover,
                            semanticLabel: photo.caption,
                            errorBuilder: (context, error, stackTrace) => Tooltip(
                              message: tr.onSetPhotoMissing,
                              child: Center(
                                child: Icon(Icons.image_not_supported_outlined, color: grey),
                              ),
                            ),
                          ),
                          if (state == OcptAssetTransferState.waitingToUpload)
                            Positioned(
                              right: 4,
                              top: 4,
                              child: Tooltip(
                                message: tr.onSetPhotoWaitingToUpload,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface.withValues(alpha: 0.8),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      Icons.arrow_upward,
                                      size: 14,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ),
        if (hasCaption)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              isPending || isNotOnRelay ? unavailableCaption : photo.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: grey),
            ),
          ),
      ],
    );
  }
}
