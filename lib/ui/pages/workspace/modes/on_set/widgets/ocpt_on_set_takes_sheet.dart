// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_segment_label.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_row.dart';

/// One other shot of the sequence of the sheet's [OcptOnSetTakesSheet.shotCode], which has takes.
typedef OcptOnSetSequenceShotRow = ({
  String code,
  String value,
  String status,
  String summary,
  VoidCallback onTap,
});

/// One sound-only take improvised on the day, as a line of [OcptOnSetTakesSheet].
typedef OcptOnSetSoundOnlyRow = ({
  String title,
  String? duration,
  String? attachedTo,
  String? label,
  VoidCallback onTap,
});

/// The sheet logging the takes of the shot shown, the most recent first.
///
/// Three segments choose what is listed: the takes of this shot, the other shots of its sequence
/// that have takes, and the sound-only takes of the day.
///
/// A row gives the number of the take (ringed in gold when it is circled), its verdict as a
/// rectangle carrying the word, and how long it ran; tapping it looks at that take. The "?" in the
/// header opens the legend of the marks.
class OcptOnSetTakesSheet extends StatefulWidget {
  /// Whether the sheet opens on its sound-only segment rather than on the takes of the shot.
  final bool isOpenedOnSounds;

  /// The code of the shot, as the title says it.
  final String shotCode;

  /// The takes of the shot, in take number order, with what each row shows besides them.
  final List<OcptOnSetTakeRowData> takeRows;

  /// The other shots of the sequence that have takes.
  final List<OcptOnSetSequenceShotRow> sequenceRows;

  /// The sound-only takes of the day, in the order they were made.
  final List<OcptOnSetSoundOnlyRow> soundOnlyRows;

  /// Called to start a new sound-only take, or null to withhold the button.
  final VoidCallback? onNewSoundOnlyRequested;

  /// Called with the number of the take to look at when a row is tapped.
  final ValueChanged<int> onTakeSelected;

  /// Called to open the legend of the marks.
  final VoidCallback onLegendRequested;

  /// Called to open the list of every shot, to look at another one, or null to withhold the
  /// magnifier.
  final VoidCallback? onAllShotsRequested;

  /// Called when the sheet is closed, or null for a sheet that is a column of the mode and never
  /// closes.
  final VoidCallback? onClosed;

  /// Whether the segments are offered; without them the sheet lists the takes of the shot alone,
  /// as it does under the body of a wide layout, whose right column holds the whole log.
  final bool hasSegments;

  /// Class constructor
  const OcptOnSetTakesSheet({
    super.key,
    this.isOpenedOnSounds = false,
    required this.shotCode,
    required this.takeRows,
    this.sequenceRows = const [],
    this.soundOnlyRows = const [],
    this.onNewSoundOnlyRequested,
    required this.onTakeSelected,
    required this.onLegendRequested,
    this.onAllShotsRequested,
    required this.onClosed,
    this.hasSegments = true,
  });

  /// Create the state holding the segment chosen.
  @override
  State<OcptOnSetTakesSheet> createState() => _OcptOnSetTakesSheetState();
}

/// The three segments of [OcptOnSetTakesSheet].
enum _OcptOnSetTakesSegment { shot, sequence, sounds }

/// The state of [OcptOnSetTakesSheet]: the segment chosen.
class _OcptOnSetTakesSheetState extends State<OcptOnSetTakesSheet> {
  /// The segment chosen.
  late _OcptOnSetTakesSegment _segment = widget.isOpenedOnSounds
      ? _OcptOnSetTakesSegment.sounds
      : _OcptOnSetTakesSegment.shot;

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final shotCode = widget.shotCode;
    final takes = widget.takeRows;
    final onTakeSelected = widget.onTakeSelected;

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: tr.onSetTakesTitle(shotCode),
          onClosed: widget.onClosed,
          actions: [
            if (widget.onAllShotsRequested != null)
              IconButton(
                tooltip: tr.onSetAllShotsTooltip,
                onPressed: widget.onAllShotsRequested,
                icon: const Icon(Icons.search),
              ),
            IconButton(
              tooltip: tr.onSetMarksLegend,
              onPressed: widget.onLegendRequested,
              icon: const Icon(Icons.help_outline),
            ),
          ],
        ),
        if (widget.hasSegments)
          Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, metrics.gap),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_OcptOnSetTakesSegment>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _OcptOnSetTakesSegment.shot,
                    label: OcptOnSetSegmentLabel(tr.onSetTakesSegmentShot),
                  ),
                  ButtonSegment(
                    value: _OcptOnSetTakesSegment.sequence,
                    label: OcptOnSetSegmentLabel(tr.onSetTakesSegmentSequence),
                  ),
                  ButtonSegment(
                    value: _OcptOnSetTakesSegment.sounds,
                    label: OcptOnSetSegmentLabel(tr.onSetTakesSegmentSounds),
                  ),
                ],
                selected: {_segment},
                onSelectionChanged: (selection) => setState(() => _segment = selection.first),
              ),
            ),
          ),
        Expanded(
          child: switch (widget.hasSegments ? _segment : _OcptOnSetTakesSegment.shot) {
            _OcptOnSetTakesSegment.shot =>
              takes.isEmpty
                  ? Center(child: Text(tr.onSetTakesEmpty))
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: takes.length,
                      itemBuilder: (context, index) => OcptOnSetTakeRow(
                        data: takes[takes.length - 1 - index],
                        onTakeSelected: onTakeSelected,
                      ),
                    ),
            _OcptOnSetTakesSegment.sequence =>
              widget.sequenceRows.isEmpty
                  ? Center(child: Text(tr.onSetTakesSequenceEmpty))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 12),
                      children: [
                        for (final row in widget.sequenceRows) _OcptOnSetSequenceShotLine(row: row),
                      ],
                    ),
            _OcptOnSetTakesSegment.sounds => _OcptOnSetSoundOnlyList(
              rows: widget.soundOnlyRows,
              onNewRequested: widget.onNewSoundOnlyRequested,
            ),
          },
        ),
      ],
    );
  }
}

/// One other shot of the sequence, a framed row: its code, its size and its status tag, then in
/// grey how many takes it has and which one is circled.
class _OcptOnSetSequenceShotLine extends StatelessWidget {
  /// The shot shown.
  final OcptOnSetSequenceShotRow row;

  /// Class constructor
  const _OcptOnSetSequenceShotLine({required this.row});

  /// Build the line as an [OcptOnSetRowFrame].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);

    return OcptOnSetRowFrame(
      onPressed: row.onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 8,
            children: [
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: row.code,
                    style: OcptOnSetTypography.of(context).listCode,
                    children: [
                      if (row.value.isNotEmpty) TextSpan(text: ' · ${row.value}', style: muted),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: theme.colorScheme.outline),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  child: Text(row.status, maxLines: 1, style: theme.textTheme.labelMedium),
                ),
              ),
            ],
          ),
          Text(row.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
        ],
      ),
    );
  }
}

/// The sound-only segment: the "New sound only" button, then the sound-only takes of the day.
class _OcptOnSetSoundOnlyList extends StatelessWidget {
  /// The sound-only takes of the day.
  final List<OcptOnSetSoundOnlyRow> rows;

  /// Called to start a new one, or null.
  final VoidCallback? onNewRequested;

  /// Class constructor
  const _OcptOnSetSoundOnlyList({required this.rows, required this.onNewRequested});

  /// Build the list.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        if (onNewRequested != null)
          Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, metrics.gap),
            child: SizedBox(
              height: metrics.large,
              child: OutlinedButton.icon(
                style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
                onPressed: onNewRequested,
                icon: const Icon(Icons.mic_none),
                label: Text(tr.onSetNewSoundOnly, style: ocptOnSetBoldLabel),
              ),
            ),
          ),
        if (rows.isEmpty)
          Padding(
            padding: EdgeInsets.all(metrics.large),
            child: Center(child: Text(tr.onSetSoundOnlyEmpty)),
          ),
        for (final row in rows)
          OcptOnSetRowFrame(
            onPressed: row.onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 10,
                  children: [
                    Expanded(child: Text(row.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.colorScheme.outline),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const SizedBox.square(
                        dimension: 26,
                        child: Icon(Icons.mic_none, size: 16),
                      ),
                    ),
                    if (row.duration != null)
                      Text(row.duration!, style: OcptOnSetTypography.of(context).listFigure),
                  ],
                ),
                if (row.label != null || row.attachedTo != null)
                  Text(
                    [?row.label, ?row.attachedTo].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
