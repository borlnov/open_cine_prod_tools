// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_take_tag_labels.dart';

/// Get the words of the tags of [take], one after the other, as a line of the takes journal shows
/// them; empty when the take has none.
String ocptOnSetTagsJoined(Tr tr, OcptOnSetState state, OcptTake take) =>
    state.tagsOf(take.id).map((tag) => ocptTakeTagText(tr, tag, state.media)).join('; ');

/// The notes of a take as its body shows them: one chip per tag, each with its cross, then the
/// "Add a note" button opening the notes sheet.
///
/// Under a read-only preview the crosses and the button are withheld, not disabled.
class OcptOnSetTakeNotes extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The take the notes are about.
  final OcptTake take;

  /// Class constructor
  const OcptOnSetTakeNotes({super.key, required this.state, required this.take});

  /// Build the notes as a [Column]: the chips, then the button.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final bloc = context.read<OcptOnSetTagsBloc>();
    final isReadOnly = state.isReadOnly;
    final tags = state.tagsOf(take.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: metrics.gap,
      children: [
        if (tags.isNotEmpty)
          Wrap(
            spacing: metrics.gap,
            runSpacing: metrics.gap,
            children: [
              for (final tag in tags)
                SizedBox(
                  height: metrics.small,
                  child: InputChip(
                    visualDensity: ocptOnSetSmallDensity(metrics),
                    label: Text(ocptTakeTagText(tr, tag, state.media)),
                    onDeleted: isReadOnly
                        ? null
                        : () => bloc.add(OcptOnSetTagsRemovedEvent(tagId: tag.id)),
                  ),
                ),
            ],
          ),
        if (!isReadOnly)
          OutlinedButton.icon(
            style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
            onPressed: () => bloc.add(OcptOnSetTagsOpenedEvent(takeId: take.id)),
            icon: const Icon(Icons.edit_note),
            label: Text(tr.onSetNotesAdd),
          ),
      ],
    );
  }
}
