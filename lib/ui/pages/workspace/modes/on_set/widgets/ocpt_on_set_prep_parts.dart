// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_prep.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_prep_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_segment_label.dart';

/// Get the topics of the continuity notes and photos [role] reads, or null for all of them: the
/// costume and the hair and make-up for their department, the props and the set dressing for the
/// set and props.
Set<OcptOnSetTopic>? ocptOnSetTopicsOf(OcptOnSetRole role) => switch (role) {
  OcptOnSetRole.hairMakeUpCostume => const {OcptOnSetTopic.costume, OcptOnSetTopic.hairMakeUp},
  OcptOnSetRole.setAndProps => const {OcptOnSetTopic.props, OcptOnSetTopic.setDressing},
  _ => null,
};

/// The two segments of the body of a department that prepares the sequence being
/// shot and the next ones, [OcptOnSetMetrics.small] high.
class OcptOnSetPrepSegments extends StatelessWidget {
  /// The segment shown.
  final OcptOnSetPrepSegment segment;

  /// Called with the segment chosen.
  final ValueChanged<OcptOnSetPrepSegment> onSelected;

  /// Class constructor
  const OcptOnSetPrepSegments({super.key, required this.segment, required this.onSelected});

  /// Build the segments as a [SegmentedButton] spanning the width of the body.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<OcptOnSetPrepSegment>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: OcptOnSetPrepSegment.prepare,
              label: OcptOnSetSegmentLabel(tr.onSetPrepSegmentPrepare),
            ),
            ButtonSegment(
              value: OcptOnSetPrepSegment.continuity,
              label: OcptOnSetSegmentLabel(tr.onSetPrepSegmentContinuity),
            ),
          ],
          selected: {segment},
          onSelectionChanged: (selection) => onSelected(selection.first),
        ),
      ),
    );
  }
}

/// The heading of a sequence of the prep: its number and its heading, marked as the current one
/// when it is the sequence being shot.
class OcptOnSetPrepSequenceTitle extends StatelessWidget {
  /// The sequence.
  final OcptOnSetPrepSequence sequence;

  /// Whether the sequence is the one of the current shot.
  final bool isCurrent;

  /// Class constructor
  const OcptOnSetPrepSequenceTitle({super.key, required this.sequence, this.isCurrent = false});

  /// Build the heading, on one line, behind the mark of the current sequence when it is one.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        spacing: 8,
        children: [
          if (isCurrent)
            Text(
              tr.onSetPrepCurrentSequence,
              style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
            ),
          Expanded(
            child: Text(
              tr.onSetPrepSequenceTitle(sequence.number, sequence.heading),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// The grey line saying there is nothing to list.
class OcptOnSetPrepEmptyLine extends StatelessWidget {
  /// The words of the line.
  final String text;

  /// Class constructor
  const OcptOnSetPrepEmptyLine({super.key, required this.text});

  /// Build the line.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    );
  }
}

/// One element a sequence needs, in a row [OcptOnSetMetrics.medium] high: its name, the note the
/// sequence gave it under it and how many are needed at the end.
class OcptOnSetPrepItemRow extends StatelessWidget {
  /// The element.
  final OcptOnSetPrepItem item;

  /// Class constructor
  const OcptOnSetPrepItemRow({super.key, required this.item});

  /// Build the row.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grey = theme.colorScheme.onSurfaceVariant;
    final quantity = item.quantity;

    return SizedBox(
      height: OcptOnSetMetrics.of(context).medium,
      child: Row(
        spacing: OcptOnSetMetrics.of(context).gap,
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (item.notes.isNotEmpty)
                  Text(
                    item.notes,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: grey),
                  ),
              ],
            ),
          ),
          if (quantity.isNotEmpty && quantity != '1')
            Text(
              Tr.of(context).onSetPrepQuantity(quantity),
              style: theme.textTheme.bodyMedium?.copyWith(color: grey),
            ),
        ],
      ),
    );
  }
}
