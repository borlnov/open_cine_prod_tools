// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_tile.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_footer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// One note of the continuity sheet: its text, the code of its shot in grey when it is about a
/// shot, and the character it names, if any.
typedef OcptOnSetContinuityRow = ({String id, String body, String? shotCode, String? character});

/// The photos then the notes of one topic, under the topic's name written in full.
typedef OcptOnSetContinuitySection = ({
  String title,
  List<OcptOnSetContinuityPhoto> photos,
  List<OcptOnSetContinuityRow> rows,
});

/// How many photos a row of the grid holds.
const _ocptOnSetPhotoColumns = 3;

/// A character the sheet can narrow the notes to.
typedef OcptOnSetContinuityChip = ({String roleId, String name});

/// The full-height continuity sheet of a sequence: what has to match from one shot to the next.
///
/// A header (the title, the magnifier opening the list of every shot, the cross), a row of chips
/// (all, then each character of the sequence), the photos (a grid of three, thumbnail and caption)
/// then the notes of each topic, and a fixed footer holding the "Photo" and "Note" buttons. A
/// button is absent (not greyed) when its callback is null, and a note or a photo is only a plain
/// row to read when [onNoteTapped] or [onPhotoTapped] is null.
///
/// An [isEmbedded] sheet sits in the body of a role: it keeps the chips and the notes and drops the
/// header and the footer, which belong to the sheet that opens over the body.
class OcptOnSetContinuitySheet extends StatelessWidget {
  /// The title of the sheet (`Continuity · sequence 2`).
  final String title;

  /// The characters the notes can be narrowed to, in order.
  final List<OcptOnSetContinuityChip> characters;

  /// The id of the character the notes are narrowed to, or null for all.
  final String? selectedRoleId;

  /// The notes, grouped by topic.
  final List<OcptOnSetContinuitySection> sections;

  /// A line saying why there is nothing to list, or null to show the notes.
  final String? emptyLine;

  /// Called with the id of the character to narrow the notes to, or null for all.
  final ValueChanged<String?> onFilterChanged;

  /// Whether the project is shared through a relay too old to carry photos, which the sheet says in
  /// one banner above the photos.
  final bool isRelayWithoutPhotos;

  /// Called with the id of the note whose row is tapped, or null to make the rows plain.
  final ValueChanged<String>? onNoteTapped;

  /// Called to open the sheet writing a note, or null to withhold the button.
  final VoidCallback? onNoteRequested;

  /// Called with the id of the photo whose tile is tapped, or null to make the tiles plain.
  final ValueChanged<String>? onPhotoTapped;

  /// Called to start a photo, or null to withhold the button.
  final VoidCallback? onPhotoRequested;

  /// Called to open the list of every shot.
  final VoidCallback onAllShotsRequested;

  /// Called when the sheet is closed, or null for a sheet that is a column of the mode and never
  /// closes.
  final VoidCallback? onClosed;

  /// Whether the sheet is a part of a body rather than a sheet of its own.
  final bool isEmbedded;

  /// Class constructor
  const OcptOnSetContinuitySheet({
    super.key,
    required this.title,
    required this.characters,
    required this.selectedRoleId,
    required this.sections,
    required this.emptyLine,
    this.isRelayWithoutPhotos = false,
    required this.onFilterChanged,
    required this.onNoteTapped,
    required this.onNoteRequested,
    required this.onPhotoTapped,
    required this.onPhotoRequested,
    required this.onAllShotsRequested,
    required this.onClosed,
    this.isEmbedded = false,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);

    return Column(
      children: [
        if (!isEmbedded)
          OcptOnSetSheetHeader(
            title: title,
            onClosed: onClosed,
            actions: [
              IconButton(
                tooltip: tr.onSetAllShotsTooltip,
                onPressed: onAllShotsRequested,
                icon: const Icon(Icons.search),
              ),
            ],
          ),
        if (isRelayWithoutPhotos)
          Material(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    Icons.cloud_off_outlined,
                    size: 18,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                  Expanded(
                    child: Text(
                      tr.onSetPhotoRelayWithoutPhotos,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (characters.isNotEmpty)
          SizedBox(
            height: metrics.small + metrics.gap,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _OcptOnSetContinuityFilterChip(
                  label: tr.onSetContinuityAllChip,
                  isSelected: selectedRoleId == null,
                  onPressed: () => onFilterChanged(null),
                ),
                for (final character in characters)
                  _OcptOnSetContinuityFilterChip(
                    label: character.name,
                    isSelected: selectedRoleId == character.roleId,
                    onPressed: () => onFilterChanged(character.roleId),
                  ),
              ],
            ),
          ),
        Expanded(
          child: emptyLine != null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      emptyLine!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView(
                  children: [
                    for (final section in sections) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(section.title, style: theme.textTheme.titleSmall),
                      ),
                      if (section.photos.isNotEmpty)
                        _OcptOnSetContinuityPhotoGrid(
                          photos: section.photos,
                          onTapped: onPhotoTapped,
                        ),
                      for (final row in section.rows)
                        _OcptOnSetContinuityRowTile(row: row, onTapped: onNoteTapped),
                    ],
                  ],
                ),
        ),
        if (!isEmbedded && (onNoteRequested != null || onPhotoRequested != null))
          OcptOnSetSheetFooter(
            child: SizedBox(
              height: metrics.large,
              child: Row(
                spacing: metrics.gap,
                children: [
                  if (onPhotoRequested != null)
                    Expanded(
                      child: OcptOnSetControl(
                        height: metrics.large,
                        onPressed: onPhotoRequested,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 8,
                          children: [
                            const Icon(Icons.photo_camera_outlined),
                            Flexible(
                              child: Text(
                                tr.onSetContinuityPhoto,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ocptOnSetBoldLabel,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (onNoteRequested != null)
                    Expanded(
                      child: OcptOnSetControl(
                        look: OcptOnSetControlLook.accent,
                        height: metrics.large,
                        onPressed: onNoteRequested,
                        child: Text(
                          tr.onSetContinuityNote,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ocptOnSetBoldLabel,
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

/// A chip of the filter row, [OcptOnSetMetrics.small] high.
class _OcptOnSetContinuityFilterChip extends StatelessWidget {
  /// The words of the chip.
  final String label;

  /// Whether the notes are narrowed to what the chip stands for.
  final bool isSelected;

  /// Called when the chip is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetContinuityFilterChip({
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  /// Build the chip as a [ChoiceChip] of the height of a small control.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);

    return Padding(
      padding: EdgeInsets.only(right: metrics.gap),
      child: SizedBox(
        height: metrics.small,
        child: ChoiceChip(
          visualDensity: ocptOnSetSmallDensity(metrics),
          label: Text(label, maxLines: 1),
          selected: isSelected,
          showCheckmark: false,
          onSelected: (_) => onPressed(),
        ),
      ),
    );
  }
}

/// One note of the sheet, [OcptOnSetMetrics.medium] high.
class _OcptOnSetContinuityRowTile extends StatelessWidget {
  /// The note.
  final OcptOnSetContinuityRow row;

  /// Called with the id of the note when the row is tapped, or null for a plain row.
  final ValueChanged<String>? onTapped;

  /// Class constructor
  const _OcptOnSetContinuityRowTile({required this.row, required this.onTapped});

  /// Build the row as a [ListTile] inside a [SizedBox] of one control height.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grey = theme.colorScheme.onSurfaceVariant;
    final character = row.character;
    final shotCode = row.shotCode;

    return OcptOnSetListRow(
      onTap: onTapped == null ? null : () => onTapped!(row.id),
      title: Text(row.body, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: character == null
          ? null
          : Text(character, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: shotCode == null
          ? null
          : Text(shotCode, style: theme.textTheme.bodyMedium?.copyWith(color: grey)),
    );
  }
}

/// The photos of one topic as a grid of three, each a square thumbnail with its caption under it.
class _OcptOnSetContinuityPhotoGrid extends StatelessWidget {
  /// The photos.
  final List<OcptOnSetContinuityPhoto> photos;

  /// Called with the id of the photo when a tile is tapped, or null for plain tiles.
  final ValueChanged<String>? onTapped;

  /// Class constructor
  const _OcptOnSetContinuityPhotoGrid({required this.photos, required this.onTapped});

  /// Build the grid as a [LayoutBuilder] over a [Wrap] of tiles one third wide.
  @override
  Widget build(BuildContext context) {
    final gap = OcptOnSetMetrics.of(context).gap;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              (constraints.maxWidth - gap * (_ocptOnSetPhotoColumns - 1)) / _ocptOnSetPhotoColumns;

          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final photo in photos)
                SizedBox(
                  width: width,
                  child: OcptOnSetPhotoTile(photo: photo, onTapped: onTapped),
                ),
            ],
          );
        },
      ),
    );
  }
}
