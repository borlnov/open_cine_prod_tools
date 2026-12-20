// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_add_menu.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_anchor.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The shot list's left dock: the sequence tree, and the `+ Add` action under it.
///
/// One entry per sequence — a screenplay scene, or the single orphan group holding the shots
/// whose scene was deleted — showing its number in the accent colour, its heading, and a muted
/// summary line. The selected sequence expands to list its shots, each with its Courier Prime
/// code, a ⚠ when it needs checking, its ellipsised shot size and a status dot.
///
/// The orphan group expands to a little more than that: its shots are sub-grouped under the
/// heading their scene had when it was deleted (they are already ordered so that each deleted
/// scene's shots stay contiguous), and each one carries an explicit delete button — deleting a
/// scene from the screenplay never destroys its shots, so this is the only place they can be
/// disposed of once they are no longer wanted.
///
/// Width-agnostic, like the screenplay's own scene panel: it fills whatever width its parent
/// `OcptWorkspaceDock` gives it and owns no background of its own.
class OcptShotListSequencePanel extends StatelessWidget {
  /// The sequences to list, in display order.
  final List<OcptShotSequence> sequences;

  /// The total number of shots across [sequences], shown next to the panel title.
  final int totalShotCount;

  /// The `OcptShotSequence.id` of the selected (expanded) sequence, or null if none is.
  final String? selectedSequenceId;

  /// The id of the selected shot, or null if none is.
  final String? selectedShotId;

  /// Called with a sequence's id when its entry is clicked.
  final ValueChanged<String> onSequenceSelected;

  /// Called with a shot's id when its entry is clicked.
  final ValueChanged<String> onShotSelected;

  /// Called when the footer's `+ Add` menu `Shot` entry is picked, or null while no shot can be
  /// created (no sequence selected, or the orphan group selected) — the button is then disabled.
  final VoidCallback? onShotCreated;

  /// Called when the footer's `+ Add` menu `Sound only` entry is picked, or null under the same
  /// conditions as [onShotCreated].
  final VoidCallback? onSoundOnlyCreated;

  /// Called with an orphaned shot's id when its delete button is clicked, or null while no shot may
  /// be deleted (a project version being previewed read-only) — no delete button is rendered then.
  ///
  /// Only the orphan group's shots carry one: a shot of a real scene is deleted from the inspector,
  /// where the whole shot is in view, whereas an orphaned shot has nowhere else to be disposed of
  /// from.
  final ValueChanged<String>? onOrphanedShotDeleted;

  /// Class constructor
  const OcptShotListSequencePanel({
    super.key,
    required this.sequences,
    required this.totalShotCount,
    required this.selectedSequenceId,
    required this.selectedShotId,
    required this.onSequenceSelected,
    required this.onShotSelected,
    required this.onShotCreated,
    required this.onSoundOnlyCreated,
    required this.onOrphanedShotDeleted,
  });

  /// Build the shot list sequence panel as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(tr.shotListSequencesPanelTitle, style: theme.textTheme.titleSmall),
              ),
              Text(
                tr.shotListShotsCount(totalShotCount),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: sequences.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    tr.shotListSequencesEmptyHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : OcptRevealScrollTarget(
                  indexOf: _sequenceIndexOf,
                  builder: (context, controller) => ListView.builder(
                    controller: controller,
                    itemCount: sequences.length,
                    itemBuilder: (context, index) => _SequenceEntry(
                      sequence: sequences[index],
                      isSelected: sequences[index].id == selectedSequenceId,
                      selectedShotId: selectedShotId,
                      onSelected: () => onSequenceSelected(sequences[index].id),
                      onShotSelected: onShotSelected,
                      onOrphanedShotDeleted: onOrphanedShotDeleted,
                    ),
                  ),
                ),
        ),
        Divider(height: 1, thickness: 1, color: theme.colorScheme.outlineVariant),
        Padding(
          padding: const EdgeInsets.all(10),
          child: OcptShotListAddMenu(
            onShotCreated: onShotCreated,
            onSoundOnlyCreated: onSoundOnlyCreated,
            builder: (context, onPressed) =>
                FilledButton(onPressed: onPressed, child: Text(tr.shotListAddAction)),
          ),
        ),
      ],
    );
  }

  /// Get the index of the entry of the sequence a `scenes` row names, or null for any other row: a
  /// shot is found by its own anchor once its sequence is expanded.
  int? _sequenceIndexOf(String tableName, String rowId) {
    if (tableName != 'scenes') {
      return null;
    }
    final index = sequences.indexWhere((sequence) => sequence.id == rowId);

    return index < 0 ? null : index;
  }
}

/// One sequence of the tree: its own clickable row, followed by its shots while it is selected.
class _SequenceEntry extends StatelessWidget {
  /// The sequence this entry shows.
  final OcptShotSequence sequence;

  /// Whether this sequence is the selected (and therefore expanded) one.
  final bool isSelected;

  /// The id of the selected shot, or null if none is.
  final String? selectedShotId;

  /// Called when the sequence's own row is clicked.
  final VoidCallback onSelected;

  /// Called with a shot's id when one of this sequence's shot rows is clicked.
  final ValueChanged<String> onShotSelected;

  /// Called with an orphaned shot's id when its delete button is clicked; only ever wired on the
  /// orphan group's own rows, and null while no shot may be deleted at all.
  final ValueChanged<String>? onOrphanedShotDeleted;

  /// Class constructor
  const _SequenceEntry({
    required this.sequence,
    required this.isSelected,
    required this.selectedShotId,
    required this.onSelected,
    required this.onShotSelected,
    required this.onOrphanedShotDeleted,
  });

  /// Build the sequence entry as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final sequence = this.sequence;
    final onOrphanedShotDeleted = this.onOrphanedShotDeleted;
    final averageDifficulty = tr.shotListAverageDifficulty(
      ocptFormatShotDifficulty(context, sequence.averageDifficulty),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onSelected,
          mouseCursor: ocpt_theme.ocptClickableCursor,
          child: ColoredBox(
            color: isSelected
                ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
                : Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      switch (sequence) {
                        OcptSceneShotSequence() => sequence.displaySceneNumber,
                        OcptOrphanShotSequence() => ocptShotListEmptyValue,
                      },
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          switch (sequence) {
                            OcptSceneShotSequence() => sequence.heading,
                            OcptOrphanShotSequence() => tr.shotListOrphanSequenceTitle,
                          },
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isSelected
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "${tr.shotListShotsCount(sequence.shotCount)} · $averageDifficulty",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (sequence is OcptSceneShotSequence)
                    OcptConflictRowMark(
                      tableName: 'scenes',
                      rowId: sequence.id,
                      mode: OcptWorkspaceMode.shotList,
                    ),
                ],
              ),
            ),
          ),
        ),
        // The expanded sequence's shot rows: plainly one per shot for a real scene, and — for the
        // orphan group — a heading row before each run of shots that came from the same deleted
        // scene, each row then carrying its own delete button.
        //
        // The runs need no grouping pass of their own: `detachShotsFromDeletedScenes` appends each
        // newly orphaned scene's shots as a block, so shots of the same
        // `OcptShot.orphanedHeading` are already contiguous in position order and a heading row is
        // simply emitted wherever the heading changes.
        if (isSelected)
          for (final (index, shot) in sequence.shots.indexed) ...[
            if (sequence is OcptOrphanShotSequence &&
                shot.orphanedHeading !=
                    (index == 0 ? null : sequence.shots[index - 1].orphanedHeading))
              _OrphanedHeadingEntry(heading: shot.orphanedHeading),
            OcptRevealAnchor(
              tableName: 'shots',
              rowId: shot.id,
              child: _ShotEntry(
                shot: shot,
                isSelected: shot.id == selectedShotId,
                onTap: () => onShotSelected(shot.id),
                onDelete: sequence is OcptOrphanShotSequence && onOrphanedShotDeleted != null
                    ? () => onOrphanedShotDeleted(shot.id)
                    : null,
              ),
            ),
          ],
      ],
    );
  }
}

/// The sub-header the orphan group shows before each run of shots that came from the same deleted
/// scene: the heading that scene had at the moment it disappeared.
class _OrphanedHeadingEntry extends StatelessWidget {
  /// The heading the deleted scene had, or null for the shots detached before the heading started
  /// being recorded.
  final String? heading;

  /// Class constructor
  const _OrphanedHeadingEntry({required this.heading});

  /// Build the orphaned heading entry as a [Padding].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(34, 8, 16, 2),
      child: Text(
        ocptShotFieldOrDash(heading),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

/// The widest a shot's code gets in its row, in logical pixels.
const double _codeMaxWidth = 96;

/// One shot row of an expanded sequence: its code, a ⚠ when it needs checking, its shot size and
/// a status dot, plus a delete button when the row is an orphaned shot's.
class _ShotEntry extends StatelessWidget {
  /// The shot this row shows.
  final OcptShot shot;

  /// Whether this shot is the selected one.
  final bool isSelected;

  /// Called when the row is clicked.
  final VoidCallback onTap;

  /// Called when the row's delete button is clicked, or null for a shot of a real scene — no
  /// delete button is rendered at all then.
  final VoidCallback? onDelete;

  /// Class constructor
  const _ShotEntry({
    required this.shot,
    required this.isSelected,
    required this.onTap,
    required this.onDelete,
  });

  /// Build the shot entry as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      child: ColoredBox(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
            : Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(34, 6, 16, 6),
          child: Row(
            children: [
              if (shot.isSoundOnly)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.mic_none_outlined, size: 12),
                ),
              // The code takes what it needs up to a cap, so that the summary stays the one flexible
              // child and the dot and the delete button keep the right edge.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _codeMaxWidth),
                child: Text(
                  ocptShotCodeLabelOf(tr, shot),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFamily: ocptMonospaceFontFamily,
                    color: isSelected
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (shot.needsCheck)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Tooltip(
                    message: tr.shotListNeedsCheckTooltip,
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 12,
                      color: ocptWarningColor(context),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ocptShotFieldOrDash(ocptShotSummaryOf(tr, shot)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ocptShotStatusColor(context, shot.status),
                ),
              ),
              OcptConflictRowMark(
                tableName: 'shots',
                rowId: shot.id,
                mode: OcptWorkspaceMode.shotList,
              ),
              if (onDelete != null)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: IconButton(
                    icon: const Icon(Icons.delete_outline, size: 14),
                    tooltip: tr.shotListDeleteOrphanedShotTooltip,
                    onPressed: onDelete,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
