// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_dashed_rounded_rect_painter.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_photo_files_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_photo_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

/// The number of tiles the photo grid fits on one row, straight from the mock-up.
const int _tilesPerRow = 4;

/// The height of a photo tile.
const double _tileHeight = 96;

/// The spacing between two tiles, horizontally and vertically alike.
const double _tileSpacing = 8;

/// "Scouting photos": the location's photos as a grid of thumbnails, and the tile that adds
/// another.
///
/// A photo with no file on this device is a **normal** state, and the tile keeps it: a photo of the
/// project says its image is not on this device (its thumbnail has not arrived yet), an address of
/// another machine says the file was not found.
class OcptLocationSheetPhotosCard extends StatelessWidget {
  /// The photos referenced for this location, in display order.
  final List<OcptAssetRef> photos;

  /// Called when the `+` tile is clicked, or null while the sheet may not be written to — the tile
  /// is then not rendered at all.
  final VoidCallback? onPhotoAddRequested;

  /// Called with a photo's asset id when its remove control is clicked, or null while it may not be
  /// used.
  final ValueChanged<String>? onPhotoRemoved;

  /// Whether a photo is being added: a tile says so, and no other one is picked meanwhile.
  final bool isImporting;

  /// Class constructor
  const OcptLocationSheetPhotosCard({
    super.key,
    required this.photos,
    required this.onPhotoAddRequested,
    required this.onPhotoRemoved,
    this.isImporting = false,
  });

  /// Build the location sheet photos card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onPhotoAddRequested = this.onPhotoAddRequested;

    return OcptResourcesSheetCard(
      title: tr.resourcesLocationPhotosCardTitle,
      hint: tr.resourcesLocationPhotosCount(photos.length),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tileWidth =
              (constraints.maxWidth - _tileSpacing * (_tilesPerRow - 1)) / _tilesPerRow;

          return Wrap(
            spacing: _tileSpacing,
            runSpacing: _tileSpacing,
            children: [
              for (final photo in photos)
                SizedBox(
                  // Keyed by the asset: the list changes as photos are removed, and a tile's state
                  // (whether its file was found) must stay with its own photo, not its position.
                  key: ValueKey(photo.id),
                  width: tileWidth,
                  height: _tileHeight,
                  child: _OcptPhotoTile(
                    photo: photo,
                    onRemoved: onPhotoRemoved == null ? null : () => onPhotoRemoved!(photo.id),
                  ),
                ),
              if (isImporting)
                SizedBox(
                  width: tileWidth,
                  height: _tileHeight,
                  child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (onPhotoAddRequested != null)
                SizedBox(
                  width: tileWidth,
                  height: _tileHeight,
                  child: _OcptAddPhotoTile(onPressed: onPhotoAddRequested),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One photo: its picture, which a tap opens, or what says why there is none when no file is on
/// this device, with the control dropping it on top.
class _OcptPhotoTile extends StatelessWidget {
  /// The photo this tile shows.
  final OcptAssetRef photo;

  /// Called when the remove control is clicked, or null while it may not be used.
  final VoidCallback? onRemoved;

  /// Class constructor
  const _OcptPhotoTile({required this.photo, required this.onRemoved});

  /// Build the photo tile as a [Tooltip].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onRemoved = this.onRemoved;

    return Tooltip(
      // A photo of the project is told by its name alone: where it sits says nothing.
      message: ocptIsOwnedAssetPath(photo.path) ? photo.displayName : photo.path,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: theme.colorScheme.surfaceContainerHigh,
              // A missing file is a state, not an error to report: the photo is kept and the tile
              // says so.
              child: OcptPhotoFilesBuilder(
                builder: (context, files) => OcptReferencedImage(
                  path: photo.thumbnailLocalPath,
                  otherPath: photo.localPath,
                  revision: files.revision,
                  fallbackBuilder: (context) =>
                      _MissingFile(isOwned: ocptIsOwnedAssetPath(photo.path)),
                  pictureBuilder: (context, picture) => _OcptOpenablePhoto(
                    onOpened: () => OcptPhotoViewerDialog.show(
                      context,
                      photo: photo,
                      caption: photo.displayName,
                    ),
                    child: picture,
                  ),
                ),
              ),
            ),
            if (onRemoved != null)
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: const Icon(Icons.close, size: 14),
                  tooltip: Tr.of(context).resourcesRemovePhotoTooltip,
                  style: IconButton.styleFrom(
                    backgroundColor: theme.colorScheme.surface.withValues(alpha: 0.7),
                    minimumSize: const Size(24, 24),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: onRemoved,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The picture of a tile, which a tap or the keyboard opens full screen.
class _OcptOpenablePhoto extends StatelessWidget {
  /// Called when the picture is opened.
  final VoidCallback onOpened;

  /// The picture.
  final Widget child;

  /// Class constructor
  const _OcptOpenablePhoto({required this.onOpened, required this.child});

  /// Build the picture under an [InkWell], whose focus then shows over it.
  @override
  Widget build(BuildContext context) => Tooltip(
    message: Tr.of(context).resourcesOpenPhotoTooltip,
    child: Stack(
      fit: StackFit.expand,
      children: [
        child,
        Material(
          type: MaterialType.transparency,
          child: InkWell(onTap: onOpened, mouseCursor: ocpt_theme.ocptClickableCursor),
        ),
      ],
    ),
  );
}

/// What a tile shows in place of a thumbnail when its path resolves to nothing.
class _MissingFile extends StatelessWidget {
  /// Whether the photo is one of the project's, which is only waited for.
  final bool isOwned;

  /// Class constructor
  const _MissingFile({required this.isOwned});

  /// Build the missing file as a [Center].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isOwned ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.error;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_not_supported_outlined, size: 18, color: color),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              isOwned
                  ? Tr.of(context).storyboardImageMissing
                  : Tr.of(context).resourcesAssetFileMissing,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The dashed tile referencing another photo, wearing the mock-up's own "drop a photo" styling.
class _OcptAddPhotoTile extends StatelessWidget {
  /// Called when the tile is clicked.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptAddPhotoTile({required this.onPressed});

  /// Build the add photo tile as a [CustomPaint].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return CustomPaint(
      painter: OcptDashedRoundedRectPainter(color: theme.colorScheme.outline),
      child: InkWell(
        onTap: onPressed,
        mouseCursor: ocpt_theme.ocptClickableCursor,
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              tr.resourcesAddPhotoAction,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
