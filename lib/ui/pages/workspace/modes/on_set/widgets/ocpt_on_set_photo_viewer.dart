// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_spec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';

/// The full-screen viewer of a continuity photo: the whole image fitted to the screen, which a
/// pinch or a wheel enlarges up to four times, so that a label or a button of a cuff is read.
///
/// The viewer asks to be closed and, when [onDeleteRequested] is not null, to delete the photo;
/// the delete button is withheld under a read-only preview. An image missing from this device is
/// a normal state: a grey screen says so. When only the thumbnail is on this device and the image
/// is being downloaded (`transfer`), the viewer shows the thumbnail enlarged and blurred under a
/// progress ring, and the sharp image replaces it once it is there; when the relay does not hold
/// the image yet, it says so instead of the ring.
class OcptOnSetPhotoViewer extends StatelessWidget {
  /// The path of the image on this device.
  final String imagePath;

  /// The caption of the photo, possibly empty.
  final String caption;

  /// The path of the thumbnail on this device, shown blurred while the image is on its way.
  final String thumbnailPath;

  /// Where the files of the photo stand.
  final OcptAssetTransferEntry transfer;

  /// Called when the viewer is closed.
  final VoidCallback onClosed;

  /// Called to ask whether the photo is to be deleted, or null to withhold the button.
  final VoidCallback? onDeleteRequested;

  /// Class constructor
  const OcptOnSetPhotoViewer({
    super.key,
    required this.imagePath,
    required this.caption,
    this.thumbnailPath = "",
    this.transfer = OcptAssetTransferEntry.unknown,
    required this.onClosed,
    required this.onDeleteRequested,
  });

  /// Build the viewer as a [Column]: a bar holding the caption and the buttons, then the image.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final grey = theme.colorScheme.onSurfaceVariant;

    return ColoredBox(
      color: Colors.black,
      child: Column(
        children: [
          Material(
            color: theme.colorScheme.surface,
            child: Row(
              children: [
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (onDeleteRequested != null)
                  IconButton(
                    tooltip: tr.onSetPhotoDeleteTooltip,
                    onPressed: onDeleteRequested,
                    icon: const Icon(Icons.delete_outline),
                  ),
                IconButton(
                  tooltip: tr.onSetSheetCloseTooltip,
                  onPressed: onClosed,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: transfer.state == OcptAssetTransferState.thumbnailOnly
                ? _OcptOnSetPhotoPreview(
                    thumbnailPath: thumbnailPath,
                    isNotOnRelay: transfer.isImageNotOnRelay,
                  )
                : InteractiveViewer(
                    maxScale: ocptOnSetPhotoMaxZoom,
                    child: SizedBox.expand(
                      child: Image.file(
                        File(imagePath),
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.image_not_supported_outlined, color: grey, size: 48),
                                const SizedBox(height: 8),
                                Text(
                                  tr.onSetPhotoMissing,
                                  style: theme.textTheme.bodyMedium?.copyWith(color: grey),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The viewer of a photo whose image is not on this device yet: its thumbnail enlarged and blurred,
/// with a progress ring while the image is downloaded, or a line saying the relay does not hold it.
class _OcptOnSetPhotoPreview extends StatelessWidget {
  /// The path of the thumbnail on this device.
  final String thumbnailPath;

  /// Whether the relay was asked for the image and does not hold it.
  final bool isNotOnRelay;

  /// Class constructor
  const _OcptOnSetPhotoPreview({required this.thumbnailPath, required this.isNotOnRelay});

  /// Build the blurred thumbnail with the ring or the line over it.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Image.file(
            File(thumbnailPath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) =>
                ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              if (!isNotOnRelay) const CircularProgressIndicator(),
              Text(
                isNotOnRelay ? tr.onSetPhotoImageNotOnRelay : tr.onSetPhotoDownloading,
                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
