// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_annotation_painter.dart';

/// The image of a storyboard panel under its marks, only to be read: it holds no gesture.
///
/// The marks are placed against the frame of the shot, the image covering it, so that frame is
/// what is drawn, centred in the room given.
class OcptStoryboardPicture extends StatelessWidget {
  /// The panel drawn.
  final OcptStoryboardPanel panel;

  /// The aspect ratio (width / height) of the frame of the shot.
  final double aspectRatio;

  /// Whether the image is shown whole, uncropped, when the panel has no mark to place.
  final bool isWhole;

  /// Whether the frame is a small one, which the thumbnail of the image is enough for.
  final bool isSmall;

  /// What to draw instead of an image that is missing.
  final WidgetBuilder fallbackBuilder;

  /// Class constructor
  const OcptStoryboardPicture({
    super.key,
    required this.panel,
    required this.aspectRatio,
    this.isWhole = false,
    this.isSmall = false,
    required this.fallbackBuilder,
  });

  /// Build the frame with its image and marks, or the whole image alone.
  @override
  Widget build(BuildContext context) {
    final path = isSmall ? panel.imageFiles?.smallPath : panel.imageFiles?.largePath;

    if (isWhole && panel.annotations.isEmpty) {
      return OcptReferencedImage(path: path, fit: BoxFit.contain, fallbackBuilder: fallbackBuilder);
    }

    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              OcptReferencedImage(path: path, fallbackBuilder: fallbackBuilder),
              if (panel.annotations.isNotEmpty)
                IgnorePointer(
                  child: CustomPaint(
                    painter: OcptStoryboardAnnotationOverlayPainter(
                      annotations: panel.annotations,
                      selectedId: null,
                      movementArrowColor: colorScheme.primary,
                      cameraMoveArrowColor: colorScheme.tertiary,
                      labelColor: colorScheme.secondary,
                      selectedColor: colorScheme.onSurface,
                      labelTextColor: colorScheme.onSurface,
                      labelBackgroundColor: colorScheme.surface.withValues(alpha: 0.85),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
