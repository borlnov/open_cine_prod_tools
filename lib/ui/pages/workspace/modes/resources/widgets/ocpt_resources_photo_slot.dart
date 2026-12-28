// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_dashed_rounded_rect_painter.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_color_swatches.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_photo_files_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_photo_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

/// The width and height of a sheet header's photo slot.
const Size ocptPhotoSlotSize = Size(104, 130);

/// A sheet header's photo slot: the referenced photo, or [placeholderBuilder]'s answer inside a
/// dashed outline while there is none, over the menu that references one, drops it, and picks the
/// record's fallback colour.
///
/// Shared by the person sheet's header and the element sheet's, which differ only in what they show
/// while no photo is referenced — a person's initials on their colour, an element's category icon.
///
/// **One anchor, both things a slot is about.** Referencing a photo and picking a colour are the
/// same question asked twice — what this record looks like — and the colour is the *fallback* for
/// the photo rather than a competing setting, so they belong behind one click rather than two
/// controls fighting for 104 px. The palette is the shared [OcptResourcesColorSwatches] grid, which
/// is also what the location sheet's colour bar opens.
///
/// A record with **no colour of its own** passes a null [currentColorIndex] and the menu then holds
/// the photo entries alone: `elements` carries no `colorIndex` column, unlike `people` and
/// `locations`, an element being read by its category's own colour
/// (`ocptBreakdownColorOf`) rather than by one somebody picked for it.
///
/// A tap on a slot showing a picture opens it large, and the menu is then behind a button in its
/// corner; on a slot showing none, the tap opens the menu.
///
/// Withheld the way every writing affordance of these sheets is: with both [onPhotoPickRequested]
/// and [onColorChanged] null there is no menu, and the picture can still be opened — which is
/// exactly what a project version being previewed should show.
class OcptResourcesPhotoSlot extends StatelessWidget {
  /// The photo this slot shows, or null while the record references none.
  final OcptAssetRef? photo;

  /// What fills the slot while no photo is referenced, or while the file at [photo]'s path resolves
  /// to nothing — see [OcptReferencedImage] for why the two read the same.
  final WidgetBuilder placeholderBuilder;

  /// The palette index the record currently wears, ringed in the menu's grid, or null while the
  /// record has no colour of its own — the grid is then not part of the menu at all.
  final int? currentColorIndex;

  /// Called when the menu's "reference a photo" entry is picked, or null while the sheet may not be
  /// written to.
  final VoidCallback? onPhotoPickRequested;

  /// Called when the menu's "remove the photo" entry is picked. Rendered only while [photo] is not
  /// null and this is not null.
  final VoidCallback? onPhotoCleared;

  /// Called with the palette index picked from the menu's grid, or null while it may not be
  /// changed — the grid is then not rendered at all, as it isn't for a null [currentColorIndex].
  final ValueChanged<int>? onColorChanged;

  /// Whether a photo is being added: the slot then says so, and offers no other pick meanwhile.
  final bool isImporting;

  /// What the viewer titles the photo with: the record's name.
  final String caption;

  /// Class constructor
  const OcptResourcesPhotoSlot({
    super.key,
    required this.photo,
    required this.caption,
    required this.placeholderBuilder,
    required this.currentColorIndex,
    required this.onPhotoPickRequested,
    required this.onPhotoCleared,
    required this.onColorChanged,
    this.isImporting = false,
  });

  /// Build the resources photo slot on the picture there is to draw.
  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    if (photo == null || isImporting) {
      return _OcptPhotoSlotBody(slot: this, content: null, onOpened: null);
    }

    return OcptPhotoFilesBuilder(
      builder: (context, files) => OcptReferencedImage(
        path: photo.thumbnailLocalPath,
        otherPath: photo.localPath,
        revision: files.revision,
        fallbackBuilder: (context) => _OcptPhotoSlotBody(slot: this, content: null, onOpened: null),
        pictureBuilder: (context, picture) => _OcptPhotoSlotBody(
          slot: this,
          content: picture,
          onOpened: () => OcptPhotoViewerDialog.show(context, photo: photo, caption: caption),
        ),
      ),
    );
  }
}

/// What an [OcptResourcesPhotoSlot] shows around [content], the picture, or around what stands
/// for none when it is null, with the menu the slot offers.
class _OcptPhotoSlotBody extends StatelessWidget {
  /// The slot drawn.
  final OcptResourcesPhotoSlot slot;

  /// The picture, or null when there is none to draw.
  final Widget? content;

  /// Called to open the picture, or null when there is none.
  final VoidCallback? onOpened;

  /// Class constructor
  const _OcptPhotoSlotBody({required this.slot, required this.content, required this.onOpened});

  /// Build the framed picture, with its menu when the slot offers one.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onPhotoPickRequested = slot.isImporting ? null : slot.onPhotoPickRequested;
    final onColorChanged = slot.onColorChanged;
    final onOpened = this.onOpened;

    final frame = ClipRRect(
      borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
      child: SizedBox(
        width: ocptPhotoSlotSize.width,
        height: ocptPhotoSlotSize.height,
        child: ColoredBox(
          color: theme.colorScheme.surfaceContainer,
          child: slot.isImporting
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : content ?? Builder(builder: slot.placeholderBuilder),
        ),
      ),
    );

    // The dashed outline says "there could be a photo here"; a slot that has one is a picture and
    // needs no invitation drawn around it.
    final framed = slot.photo == null
        ? CustomPaint(
            painter: OcptDashedRoundedRectPainter(color: theme.colorScheme.outline),
            child: frame,
          )
        : frame;

    if (onPhotoPickRequested == null && onColorChanged == null) {
      return onOpened == null ? framed : _OcptPhotoOpener(onOpened: onOpened, child: framed);
    }

    return _OcptPhotoSlotMenu(
      hasPhoto: slot.photo != null,
      currentColorIndex: slot.currentColorIndex,
      // Both halves have to be there for the grid to mean anything: an index with no callback is a
      // read-only preview, and a callback with no index names no record's colour to ring.
      showsColors: slot.currentColorIndex != null && onColorChanged != null,
      onPhotoPickRequested: onPhotoPickRequested,
      onPhotoCleared: slot.isImporting ? null : slot.onPhotoCleared,
      onColorChanged: onColorChanged,
      onOpened: onOpened,
      slot: framed,
    );
  }
}

/// A slot whose picture a tap opens.
class _OcptPhotoOpener extends StatelessWidget {
  /// Called when the slot is tapped.
  final VoidCallback onOpened;

  /// The slot.
  final Widget child;

  /// Class constructor
  const _OcptPhotoOpener({required this.onOpened, required this.child});

  /// Build the tappable slot.
  @override
  Widget build(BuildContext context) => Tooltip(
    message: Tr.of(context).resourcesOpenPhotoTooltip,
    child: InkWell(
      onTap: onOpened,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
      child: child,
    ),
  );
}

/// The [MenuAnchor] popover [OcptResourcesPhotoSlot] opens: the two photo entries, then the
/// palette.
class _OcptPhotoSlotMenu extends StatelessWidget {
  /// Whether a photo is referenced, which is what decides the wording of the first entry and
  /// whether the second one exists at all.
  final bool hasPhoto;

  /// The palette index the record currently wears, or null while it has none.
  final int? currentColorIndex;

  /// Whether the menu carries the palette grid at all.
  final bool showsColors;

  /// Called when the reference entry is picked, or null while it may not be used.
  final VoidCallback? onPhotoPickRequested;

  /// Called when the remove entry is picked, or null while it may not be used.
  final VoidCallback? onPhotoCleared;

  /// Called with the palette index picked, or null while it may not be changed.
  final ValueChanged<int>? onColorChanged;

  /// Called to open the picture, or null when there is none: a tap on the slot then opens the
  /// menu, and otherwise a button in its corner does.
  final VoidCallback? onOpened;

  /// The slot the popover is anchored on.
  final Widget slot;

  /// Class constructor
  const _OcptPhotoSlotMenu({
    required this.hasPhoto,
    required this.currentColorIndex,
    required this.showsColors,
    required this.onPhotoPickRequested,
    required this.onPhotoCleared,
    required this.onColorChanged,
    required this.onOpened,
    required this.slot,
  });

  /// Build the photo slot menu as a [MenuAnchor].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onPhotoPickRequested = this.onPhotoPickRequested;
    final onPhotoCleared = this.onPhotoCleared;
    final onColorChanged = this.onColorChanged;

    return MenuAnchor(
      menuChildren: [
        if (onPhotoPickRequested != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.image_outlined, size: 16),
            onPressed: onPhotoPickRequested,
            child: Text(hasPhoto ? tr.resourcesReplacePhotoAction : tr.resourcesAddPhotoMenuAction),
          ),
        if (hasPhoto && onPhotoCleared != null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.close, size: 16),
            onPressed: onPhotoCleared,
            child: Text(tr.resourcesRemovePhotoAction),
          ),
        if (onPhotoPickRequested != null && showsColors) const Divider(height: 1),
        if (showsColors && onColorChanged != null)
          OcptResourcesColorSwatches(
            currentColorIndex: currentColorIndex!,
            onSelected: onColorChanged,
          ),
      ],
      builder: (context, controller, child) {
        final message = showsColors
            ? tr.resourcesPhotoSlotTooltip
            : tr.resourcesPhotoSlotPhotoOnlyTooltip;
        void toggle() => controller.isOpen ? controller.close() : controller.open();
        final onOpened = this.onOpened;

        if (onOpened == null) {
          return Tooltip(
            message: message,
            child: InkWell(
              onTap: toggle,
              mouseCursor: ocpt_theme.ocptClickableCursor,
              borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
              child: slot,
            ),
          );
        }

        return Stack(
          children: [
            _OcptPhotoOpener(onOpened: onOpened, child: slot),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                icon: const Icon(Icons.more_horiz, size: 16),
                tooltip: message,
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface.withValues(alpha: 0.7),
                  minimumSize: const Size(32, 32),
                  padding: EdgeInsets.zero,
                ),
                onPressed: toggle,
              ),
            ),
          ],
        );
      },
    );
  }
}
