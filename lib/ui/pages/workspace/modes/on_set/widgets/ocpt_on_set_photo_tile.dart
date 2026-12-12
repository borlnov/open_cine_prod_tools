// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// One photo of the continuity sheet: the path of its thumbnail on this device, and the caption
/// written under it.
typedef OcptOnSetContinuityPhoto = ({String id, String caption, String thumbnailPath});

/// The thumbnail of a continuity photo with its one-line caption under it, a square of the width it
/// is given.
///
/// A thumbnail missing from this device is a normal state: the tile is grey and says so, and no
/// error is reported.
class OcptOnSetPhotoTile extends StatelessWidget {
  /// The photo.
  final OcptOnSetContinuityPhoto photo;

  /// Called with the id of the photo when the tile is tapped, or null to make it plain.
  final ValueChanged<String>? onTapped;

  /// Class constructor
  const OcptOnSetPhotoTile({super.key, required this.photo, required this.onTapped});

  /// Build the tile as a [Column]: the square thumbnail, then the caption.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grey = theme.colorScheme.onSurfaceVariant;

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
                onTap: onTapped == null ? null : () => onTapped!(photo.id),
                child: Image.file(
                  File(photo.thumbnailPath),
                  fit: BoxFit.cover,
                  semanticLabel: photo.caption,
                  errorBuilder: (context, error, stackTrace) => Tooltip(
                    message: Tr.of(context).onSetPhotoMissing,
                    child: Center(child: Icon(Icons.image_not_supported_outlined, color: grey)),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            photo.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: grey),
          ),
        ),
      ],
    );
  }
}
