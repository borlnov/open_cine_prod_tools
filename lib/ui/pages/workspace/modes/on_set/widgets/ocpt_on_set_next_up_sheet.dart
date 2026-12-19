// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The sheet listing what the day still holds, in the order the schedule runs it.
///
/// `New shot` comes first, framed. A shot line is a framed row to tap to look at the shot: its
/// hour, its code, its size and its description ellipsised, and at the right its status as a tag or
/// the dot of a shot to complete; the shot being shot is tinted with the accent. A planned sound-
/// only take shows a microphone instead of the size. What is not a shot (a meal, a move) is a bare
/// grey line that only gives its hour. Under the list, two folded rows, `Shot (n)` for the
/// validated shots and `To redo (n)` for the shots to redo, unfold their shots and are absent at
/// zero; a validated shot leaves the main list for its folded group, a shot to redo stays in both.
class OcptOnSetNextUpSheet extends StatefulWidget {
  /// The lines of the day.
  final List<OcptOnSetLine> lines;

  /// The id of the shot being shot, or null while there is none.
  final String? liveShotId;

  /// Called with the id of the shot to look at when a shot line is tapped.
  final ValueChanged<String> onShotSelected;

  /// Called to open the sheet adding a shot, or null to withhold the line (a read-only preview, a
  /// day with no sequence to add to).
  final VoidCallback? onNewShotRequested;

  /// Called when the sheet is closed, or null for a sheet that is a column of the mode and never
  /// closes.
  final VoidCallback? onClosed;

  /// Class constructor
  const OcptOnSetNextUpSheet({
    super.key,
    required this.lines,
    required this.liveShotId,
    required this.onShotSelected,
    required this.onClosed,
    this.onNewShotRequested,
  });

  /// Create the state holding which folded group is unfolded.
  @override
  State<OcptOnSetNextUpSheet> createState() => _OcptOnSetNextUpSheetState();
}

/// The state of [OcptOnSetNextUpSheet]: whether each folded group is unfolded.
class _OcptOnSetNextUpSheetState extends State<OcptOnSetNextUpSheet> {
  /// Whether the group of the validated shots is unfolded.
  bool _isShotUnfolded = false;

  /// Whether the group of the shots to redo is unfolded.
  bool _isRedoUnfolded = false;

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final lines = widget.lines;
    final validated = [
      for (final line in lines)
        if (line is OcptOnSetShotLine && line.shot.status == OcptShotStatus.shot) line,
    ];
    final redo = [
      for (final line in lines)
        if (line is OcptOnSetShotLine && line.shot.status == OcptShotStatus.retake) line,
    ];
    final main = [
      for (final line in lines)
        if (!(line is OcptOnSetShotLine && line.shot.status == OcptShotStatus.shot)) line,
    ];

    // Every row of the list, in order: the new shot, the lines, then the folded groups, each
    // followed by its shots once unfolded. The list is built lazily from them.
    final entries = <_OcptOnSetNextUpEntry>[
      if (widget.onNewShotRequested != null) const _OcptOnSetNextUpEntry.newShot(),
      if (lines.isEmpty) const _OcptOnSetNextUpEntry.empty(),
      for (final line in main) _OcptOnSetNextUpEntry.line(line),
      if (validated.isNotEmpty) const _OcptOnSetNextUpEntry.shotGroup(),
      if (validated.isNotEmpty && _isShotUnfolded)
        for (final line in validated) _OcptOnSetNextUpEntry.line(line),
      if (redo.isNotEmpty) const _OcptOnSetNextUpEntry.redoGroup(),
      if (redo.isNotEmpty && _isRedoUnfolded)
        for (final line in redo) _OcptOnSetNextUpEntry.line(line),
    ];

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetNextUpTitle, onClosed: widget.onClosed),
        Expanded(
          child: lines.isEmpty && widget.onNewShotRequested == null
              ? Center(child: Text(tr.onSetNextUpEmpty))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final line = entry.line;
                    if (line != null) {
                      return _OcptOnSetNextUpRow(
                        line: line,
                        liveShotId: widget.liveShotId,
                        onShotSelected: widget.onShotSelected,
                      );
                    }

                    return switch (entry.kind) {
                      _OcptOnSetNextUpEntryKind.newShot => OcptOnSetRowFrame(
                        onPressed: widget.onNewShotRequested,
                        child: Row(
                          spacing: 8,
                          children: [
                            const Icon(Icons.add, size: 20),
                            Expanded(
                              child: Text(
                                tr.onSetNewShotOpen,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ocptOnSetBoldLabel,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _OcptOnSetNextUpEntryKind.empty => Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(tr.onSetNextUpEmpty)),
                      ),
                      _OcptOnSetNextUpEntryKind.shotGroup => _OcptOnSetFoldedGroup(
                        title: tr.onSetNextUpShotGroup(validated.length),
                        isUnfolded: _isShotUnfolded,
                        onToggled: () => setState(() => _isShotUnfolded = !_isShotUnfolded),
                      ),
                      _OcptOnSetNextUpEntryKind.redoGroup => _OcptOnSetFoldedGroup(
                        title: tr.onSetNextUpRedoGroup(redo.length),
                        isUnfolded: _isRedoUnfolded,
                        onToggled: () => setState(() => _isRedoUnfolded = !_isRedoUnfolded),
                      ),
                      _OcptOnSetNextUpEntryKind.line => const SizedBox.shrink(),
                    };
                  },
                ),
        ),
      ],
    );
  }
}

/// What a row of the next-up list is.
enum _OcptOnSetNextUpEntryKind {
  /// The row creating a shot.
  newShot,

  /// The line saying the day holds nothing.
  empty,

  /// A line of the day.
  line,

  /// The folded row of the validated shots.
  shotGroup,

  /// The folded row of the shots to redo.
  redoGroup,
}

/// One row of the next-up list, before it is built: its kind and, for a line, the line.
class _OcptOnSetNextUpEntry {
  /// What the row is.
  final _OcptOnSetNextUpEntryKind kind;

  /// The line of a [_OcptOnSetNextUpEntryKind.line] row, or null.
  final OcptOnSetLine? line;

  /// Create the row creating a shot.
  const _OcptOnSetNextUpEntry.newShot() : kind = _OcptOnSetNextUpEntryKind.newShot, line = null;

  /// Create the row saying the day holds nothing.
  const _OcptOnSetNextUpEntry.empty() : kind = _OcptOnSetNextUpEntryKind.empty, line = null;

  /// Create the row of [line].
  const _OcptOnSetNextUpEntry.line(OcptOnSetLine this.line) : kind = _OcptOnSetNextUpEntryKind.line;

  /// Create the folded row of the validated shots.
  const _OcptOnSetNextUpEntry.shotGroup() : kind = _OcptOnSetNextUpEntryKind.shotGroup, line = null;

  /// Create the folded row of the shots to redo.
  const _OcptOnSetNextUpEntry.redoGroup() : kind = _OcptOnSetNextUpEntryKind.redoGroup, line = null;
}

/// The row of a folded group of the next-up list: a framed row with the name of the group and its
/// count, whose shots the list shows under it once unfolded.
class _OcptOnSetFoldedGroup extends StatelessWidget {
  /// The name of the group with its count.
  final String title;

  /// Whether the shots of the group are shown.
  final bool isUnfolded;

  /// Called when the row is tapped.
  final VoidCallback onToggled;

  /// Class constructor
  const _OcptOnSetFoldedGroup({
    required this.title,
    required this.isUnfolded,
    required this.onToggled,
  });

  /// Build the row.
  @override
  Widget build(BuildContext context) => OcptOnSetRowFrame(
    onPressed: onToggled,
    child: Row(
      children: [
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Icon(isUnfolded ? Icons.expand_less : Icons.expand_more, size: 22),
      ],
    ),
  );
}

/// One line of [OcptOnSetNextUpSheet].
class _OcptOnSetNextUpRow extends StatelessWidget {
  /// The line to show.
  final OcptOnSetLine line;

  /// The id of the shot being shot, if any.
  final String? liveShotId;

  /// Called with the id of the shot to look at when a shot line is tapped.
  final ValueChanged<String> onShotSelected;

  /// Class constructor
  const _OcptOnSetNextUpRow({
    required this.line,
    required this.liveShotId,
    required this.onShotSelected,
  });

  /// Build the row as a framed [OcptOnSetRowFrame], or a bare one for what is not a shot.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final typography = OcptOnSetTypography.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final startMinute = line.startMinute;
    final hour = startMinute == null ? "" : ocptFormatDayMinute(startMinute);
    final hourWidget = SizedBox(width: 52, child: Text(hour, style: typography.listFigure));
    final current = line;
    final isLive = current is OcptOnSetShotLine && current.shot.id == liveShotId;

    if (current is OcptOnSetShotLine) {
      final shot = current.shot;
      final description = shot.isSoundOnly
          ? ocptShotSummaryOf(tr, shot)
          : [shot.shotSize, shot.framing].where((part) => part.isNotEmpty).join(' · ');
      final status = switch (shot.status) {
        OcptShotStatus.shot => tr.onSetStatusValidated,
        OcptShotStatus.retake => tr.onSetRedoShot,
        OcptShotStatus.toShoot => null,
      };

      return OcptOnSetRowFrame(
        isSelected: isLive,
        onPressed: () => onShotSelected(shot.id),
        child: Row(
          spacing: 8,
          children: [
            hourWidget,
            if (shot.isSoundOnly) const Icon(Icons.mic_none, size: 18),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: ocptShotCodeLabelOf(tr, shot), style: typography.listCode),
                    if (description.isNotEmpty) TextSpan(text: ' · $description', style: muted),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (shot.needsCheck)
              Icon(Icons.circle, size: 10, color: ocptWarningColor(context))
            else if (status != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: theme.colorScheme.outline),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  child: Text(status, maxLines: 1, style: theme.textTheme.labelMedium),
                ),
              ),
          ],
        ),
      );
    }

    final other = current as OcptOnSetOtherLine;
    final label = other.label.isEmpty ? ocptShootingBlockKindLabel(tr, other.kind) : other.label;

    return OcptOnSetRowFrame.bare(
      child: Row(
        spacing: 8,
        children: [
          hourWidget,
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}
