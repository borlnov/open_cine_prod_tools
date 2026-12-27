// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_prep.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_prep_segment.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_pictures_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_prep_parts.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';

/// The body of the on-set mode for the set decoration, props and effects department, who ask what
/// the sequence being shot and the next ones need.
///
/// Two segments: what the breakdown plans for the sequence being shot, first and marked as the
/// current one, and for the one that follows it and the one after (props, set dressing, vehicles,
/// animals and special equipment, one 56 px row each with its quantity and note), and the
/// continuity notes and photos of the props and the set. What to prepare opens on the storyboard
/// strip and the floor plan of the shot shown ([OcptOnSetPicturesBody]). The body only reads: the
/// segment is a choice of the view, never written.
class OcptOnSetSetPropsBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Whether the two segments are offered, which is not the case in the wide layout, where the
  /// continuity sits in a column of its own and the body only ever holds what to prepare.
  final bool hasSegments;

  /// Class constructor
  const OcptOnSetSetPropsBody({super.key, required this.state, this.hasSegments = true});

  /// Build the segments over the segment chosen, or what to prepare alone.
  @override
  Widget build(BuildContext context) {
    if (!hasSegments) {
      return _OcptOnSetSetPropsPrepare(state: state, isWide: true);
    }

    return Column(
      children: [
        OcptOnSetPrepSegments(
          segment: state.prepSegment,
          onSelected: (segment) => context.read<OcptOnSetBloc>().add(
            OcptOnSetPrepSegmentSelectedEvent(segment: segment),
          ),
        ),
        Expanded(
          child: switch (state.prepSegment) {
            OcptOnSetPrepSegment.prepare => _OcptOnSetSetPropsPrepare(state: state, isWide: false),
            OcptOnSetPrepSegment.continuity => OcptOnSetContinuityPanel(
              state: state,
              topics: ocptOnSetTopicsOf(OcptOnSetRole.setAndProps),
              isEmbedded: true,
            ),
          },
        ),
      ],
    );
  }
}

/// The pictures of the shot shown, then what the sequence being shot and the next ones need from
/// the department, sequence by sequence.
class _OcptOnSetSetPropsPrepare extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Whether the body is the centre of the wide layout.
  final bool isWide;

  /// Class constructor
  const _OcptOnSetSetPropsPrepare({required this.state, required this.isWide});

  /// Build the pictures and the sequences, or the line saying none follows.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final prep = state.prep;

    return OcptOnSetPicturesBody(
      state: state,
      shot: state.shownShot,
      isWide: isWide,
      after: [
        if (prep.current != null)
          _OcptOnSetSetPropsSequence(sequence: prep.current!, isCurrent: true),
        if (prep.sequences.isEmpty) OcptOnSetPrepEmptyLine(text: tr.onSetPrepNoSequence),
        for (final sequence in prep.sequences)
          _OcptOnSetSetPropsSequence(sequence: sequence, isCurrent: false),
        SizedBox(height: OcptOnSetMetrics.of(context).gap),
      ],
    );
  }
}

/// One sequence of the prep: its title, then what the department prepares for it by category, or
/// the line saying the breakdown holds nothing for it.
class _OcptOnSetSetPropsSequence extends StatelessWidget {
  /// The sequence.
  final OcptOnSetPrepSequence sequence;

  /// Whether the sequence is the one of the current shot.
  final bool isCurrent;

  /// Class constructor
  const _OcptOnSetSetPropsSequence({required this.sequence, required this.isCurrent});

  /// Build the title and the elements by category.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: OcptOnSetMetrics.of(context).gap,
      children: [
        OcptOnSetPrepSequenceTitle(sequence: sequence, isCurrent: isCurrent),
        if (sequence.itemsOf(ocptOnSetSetAndPropsCategories).isEmpty)
          OcptOnSetPrepEmptyLine(text: tr.onSetPrepNoBreakdown)
        else
          for (final category in ocptOnSetSetAndPropsCategories)
            if (sequence.itemsOf([category]).isNotEmpty) ...[
              Text(
                ocptElementCategoryLabel(tr, category),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final item in sequence.itemsOf([category])) OcptOnSetPrepItemRow(item: item),
            ],
      ],
    );
  }
}
