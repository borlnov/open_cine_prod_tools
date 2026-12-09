// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_layout.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_coverage_range.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_fountain_line_type_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The shot inspector's "Scenario coverage" section: a **read-only** list of the extracts the
/// selected shot covers, one entry per range, in the order they read in the sequence.
///
/// The selecting itself happens in `OcptShotCoverageDialog`, opened by this section's own
/// `Select…` button ([onSelectRequested]): the right dock is too narrow to click words in
/// comfortably, and a shot's coverage is read far more often than it is authored, so the dock
/// shows what was selected while the dialog is where it gets selected. Nothing here is clickable
/// but that button and [onClearAll] — a single range is removed from the dialog, by clicking the
/// text it covers.
///
/// [layout] is null for an orphaned shot: its sequence's text is gone, so there is nothing left to
/// quote (nor to select), and a short hint replaces both the list and the button.
class OcptShotCoverageSummary extends StatelessWidget {
  /// The selected shot's sequence, laid out into blocks and words, or null for an orphaned shot.
  final OcptScriptWordLayout? layout;

  /// The selected shot's own coverage ranges.
  final List<OcptShotCoverageRange> ownRanges;

  /// Every other shot's coverage ranges of [layout]'s scene, keyed by that shot's code.
  final Map<String, List<OcptShotCoverageRange>> otherShotsRanges;

  /// The ids of [ownRanges] currently disagreeing with the sequence's text, which is what marks an
  /// extract as `modified`.
  final Set<String> staleRangeIds;

  /// Called when the `Select…` button is clicked, to open the coverage dialog, or null while a
  /// shot's coverage may not be changed (a project version being previewed read-only) — the button
  /// is then not rendered at all.
  final VoidCallback? onSelectRequested;

  /// Called when the `Clear all` action is clicked, null under the same condition as
  /// [onSelectRequested] and with the same effect.
  final VoidCallback? onClearAll;

  /// Class constructor
  const OcptShotCoverageSummary({
    super.key,
    required this.layout,
    required this.ownRanges,
    required this.otherShotsRanges,
    required this.staleRangeIds,
    required this.onSelectRequested,
    required this.onClearAll,
  });

  /// Build the shot coverage summary as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final layout = this.layout;

    if (layout == null) {
      return Text(
        tr.shotListCoverageOrphanHint,
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      );
    }

    final ranges = layout.rangesInReadingOrder(ownRanges);
    final wordsCovered = tr.shotListCoverageWordsCovered(
      layout.countCoveredWords(ownRanges),
      _totalWordCount(layout),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onSelectRequested != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: onSelectRequested,
              icon: const Icon(Icons.highlight_alt_outlined, size: 16),
              label: Text(tr.shotListCoverageSelectAction),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (ranges.isEmpty)
          Text(
            tr.shotListCoverageEmptyHint,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          )
        else
          for (final range in ranges)
            _OcptShotCoverageExtract(
              layout: layout,
              range: range,
              otherShotsRanges: otherShotsRanges,
              isModified: staleRangeIds.contains(range.id),
            ),
        const SizedBox(height: 4),
        Text(
          "$wordsCovered · ${tr.shotListCoverageRangesCount(ranges.length)}",
          style: theme.textTheme.bodySmall,
        ),
        if (ranges.isNotEmpty && onClearAll != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onClearAll,
              child: Text(tr.shotListCoverageClearAllAction),
            ),
          ),
      ],
    );
  }

  /// Get the total number of words across every block of [layout], the denominator of the footer's
  /// `N words covered of M` counter.
  int _totalWordCount(OcptScriptWordLayout layout) =>
      layout.blocks.fold(0, (total, block) => total + block.words.length);
}

/// One covered extract of [OcptShotCoverageSummary]: the types of the blocks it runs through, the
/// text itself between quotation marks (line breaks and all, since a range may span several
/// blocks), a `modified` badge when it no longer matches the screenplay, and the codes of the
/// other shots covering the same text.
class _OcptShotCoverageExtract extends StatelessWidget {
  /// The layout [range] was recorded against.
  final OcptScriptWordLayout layout;

  /// The range quoted.
  final OcptShotCoverageRange range;

  /// Every other shot's coverage ranges of this scene, keyed by that shot's code.
  final Map<String, List<OcptShotCoverageRange>> otherShotsRanges;

  /// Whether [range] no longer matches the text it was recorded against.
  final bool isModified;

  /// Class constructor
  const _OcptShotCoverageExtract({
    required this.layout,
    required this.range,
    required this.otherShotsRanges,
    required this.isModified,
  });

  /// Build the shot coverage extract as a [Padding].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    final otherCodes = [
      for (final entry in otherShotsRanges.entries)
        if (entry.value.any(_overlapsRange)) entry.key,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _blockTypesLabel(tr),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (isModified) ...[const SizedBox(width: 6), const _OcptShotCoverageModifiedBadge()],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            tr.shotListCoverageExtract(layout.coveredTextOf(range)),
            style: theme.textTheme.bodySmall,
          ),
          if (otherCodes.isNotEmpty)
            Text(
              tr.shotListCoverageAlsoCoveredBy(otherCodes.join(" · ")),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: ocptMonospaceFontFamily,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  /// Get the label of the blocks [range] runs through, in reading order, as `ACTION → DIALOGUE`.
  ///
  /// Two consecutive blocks of the same type are named once: a range covering three lines of one
  /// action paragraph reads `ACTION`, not `ACTION → ACTION → ACTION`.
  String _blockTypesLabel(Tr tr) {
    final labels = <String>[];
    for (final block in layout.blocksSpannedBy(range)) {
      final label = ocptFountainLineTypeLabel(tr, block.type).toUpperCase();
      if (labels.isEmpty || labels.last != label) {
        labels.add(label);
      }
    }

    return labels.join(" → ");
  }

  /// Tell whether [other] overlaps the quoted [range] at all: what decides whether the shot owning
  /// [other] is named under this extract.
  bool _overlapsRange(OcptShotCoverageRange other) =>
      other.startOffset < range.endOffset && other.endOffset > range.startOffset;
}

/// The small `Modified` badge shown next to an extract whose covered text changed since it was
/// recorded, in the same warning colour as every other "needs attention" marker of this mode.
class _OcptShotCoverageModifiedBadge extends StatelessWidget {
  /// Class constructor
  const _OcptShotCoverageModifiedBadge();

  /// Build the shot coverage modified badge as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final color = ocptWarningColor(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
      ),
      child: Text(
        tr.shotListCoverageModifiedBadge,
        style: theme.textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
