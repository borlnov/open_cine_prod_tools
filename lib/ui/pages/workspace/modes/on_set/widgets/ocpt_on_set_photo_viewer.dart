// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_spec.dart';

/// The full-screen viewer of a continuity photo: the whole image fitted to the screen, which a
/// pinch or a wheel enlarges up to four times, so that a label or a button of a cuff is read.
///
/// The viewer asks to be closed and, when [onDeleteRequested] is not null, to delete the photo;
/// the delete button is withheld under a read-only preview. An image missing from this device is
/// a normal state: a grey screen says so.
class OcptOnSetPhotoViewer extends StatelessWidget {
  /// The path of the image on this device.
  final String imagePath;

  /// The caption of the photo, possibly empty.
  final String caption;

  /// Called when the viewer is closed.
  final VoidCallback onClosed;

  /// Called to ask whether the photo is to be deleted, or null to withhold the button.
  final VoidCallback? onDeleteRequested;

  /// Class constructor
  const OcptOnSetPhotoViewer({
    super.key,
    required this.imagePath,
    required this.caption,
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
            child: InteractiveViewer(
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
