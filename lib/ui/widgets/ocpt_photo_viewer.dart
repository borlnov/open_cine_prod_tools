// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The most a photo can be enlarged in [OcptPhotoViewer].
const ocptPhotoViewerMaxZoom = 4.0;

/// What [OcptPhotoViewer] shows of a photo whose image is not on this device: the thumbnail at
/// `thumbnailPath`, the sentence `message` saying why, a progress ring while `isInProgress`, and
/// the thumbnail blurred when `isBlurred`.
typedef OcptPhotoViewerWaiting = ({
  String thumbnailPath,
  String message,
  bool isInProgress,
  bool isBlurred,
});

/// The full-screen viewer of a photo of the project: the whole image fitted to the screen, which a
/// pinch or a wheel enlarges up to four times, so that a label or a button of a cuff is read.
///
/// The viewer asks to be closed and, when [onDeleteRequested] is not null, to delete the photo;
/// the delete button is withheld when the callback is null. An image missing from this device is
/// a normal state: a grey screen says so. While [waiting] is given, the viewer shows its thumbnail
/// and sentence instead, and the sharp image replaces them once the caller drops it.
class OcptPhotoViewer extends StatelessWidget {
  /// The path of the image on this device.
  final String imagePath;

  /// The caption of the photo, possibly empty.
  final String caption;

  /// What to show while the image is not on this device, or null to draw the image.
  final OcptPhotoViewerWaiting? waiting;

  /// Called when the viewer is closed.
  final VoidCallback onClosed;

  /// Called to ask whether the photo is to be deleted, or null to withhold the button.
  final VoidCallback? onDeleteRequested;

  /// Class constructor
  const OcptPhotoViewer({
    super.key,
    required this.imagePath,
    required this.caption,
    this.waiting,
    required this.onClosed,
    this.onDeleteRequested,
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
            child: waiting != null
                ? _OcptPhotoViewerPreview(waiting: waiting!)
                : InteractiveViewer(
                    maxScale: ocptPhotoViewerMaxZoom,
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

/// The viewer of a photo whose image is not on this device: its thumbnail, with the ring and the
/// sentence over it.
class _OcptPhotoViewerPreview extends StatelessWidget {
  /// What to show.
  final OcptPhotoViewerWaiting waiting;

  /// Class constructor
  const _OcptPhotoViewerPreview({required this.waiting});

  /// Build the thumbnail with the ring and the sentence over it.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final thumbnail = Image.file(
      File(waiting.thumbnailPath),
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) =>
          ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        if (waiting.isBlurred)
          ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: thumbnail)
        else
          thumbnail,
        Align(
          alignment: waiting.isBlurred ? Alignment.center : Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                if (waiting.isInProgress) const CircularProgressIndicator(),
                DecoratedBox(
                  decoration: const BoxDecoration(color: Colors.black54),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      waiting.message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
