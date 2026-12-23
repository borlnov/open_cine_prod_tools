// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_take_tag_labels.dart';

/// The notes of a take as chips, each with its cross taking the note off: every note of the take,
/// or only those of one [family].
///
/// A take with no note, or none of the family, draws nothing. Under a read-only preview the
/// crosses are withheld, not disabled.
class OcptOnSetTakeTagChips extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The take the notes are about.
  final OcptTake take;

  /// The family the chips are limited to, or null for every note of the take.
  final OcptTakeTagFamily? family;

  /// Class constructor
  const OcptOnSetTakeTagChips({super.key, required this.state, required this.take, this.family});

  /// Build the chips as a [Wrap].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final bloc = context.read<OcptOnSetTagsBloc>();
    final tags = [
      for (final tag in state.tagsOf(take.id))
        if (family == null || tag.family == family) tag,
    ];

    return Wrap(
      spacing: metrics.gap,
      runSpacing: metrics.gap,
      children: [
        for (final tag in tags)
          SizedBox(
            height: metrics.small,
            child: InputChip(
              visualDensity: ocptOnSetSmallDensity(metrics),
              label: Text(ocptTakeTagText(tr, tag, state.media)),
              onDeleted: state.isReadOnly
                  ? null
                  : () => bloc.add(OcptOnSetTagsRemovedEvent(tagId: tag.id)),
            ),
          ),
      ],
    );
  }
}
