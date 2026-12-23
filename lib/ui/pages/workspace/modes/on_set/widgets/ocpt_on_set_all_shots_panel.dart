// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_all_shots.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_all_shots_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// The "All shots" sheet of the on-set mode, wired to the mode: it filters the shots of every
/// episode with what the bloc holds and hands each gesture to the bloc.
class OcptOnSetAllShotsPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetAllShotsPanel({super.key, required this.state});

  /// Build the sheet.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetAllShotsBloc, OcptOnSetAllShotsState>(
    builder: (context, listState) {
      final tr = Tr.of(context);
      final bloc = context.read<OcptOnSetAllShotsBloc>();
      final shownId = state.shownShot?.id;
      final groups = ocptOnSetAllShots(
        shotLists: state.shotLists,
        query: listState.query,
        isShotOnly: listState.isShotOnly,
        sceneId: listState.sceneId,
        searchTextOf: (shot) => "${_codeOf(tr, shot)} ${_descriptionOf(tr, shot)}",
        hasTakesOf: (shot) => state.takesOf(shot.id).isNotEmpty,
      );

      return OcptOnSetAllShotsSheet(
        initialQuery: listState.query,
        isShotOnly: listState.isShotOnly,
        sequences: [
          for (final list in state.shotLists)
            for (final sequence in list.sequences)
              if (sequence is OcptSceneShotSequence)
                (
                  sceneId: sequence.sceneId,
                  heading: "${sequence.displaySceneNumber} · ${sequence.heading.toUpperCase()}",
                ),
        ],
        selectedSceneId: listState.sceneId,
        sections: [
          for (final group in groups)
            (
              heading: group.heading ?? tr.onSetAllShotsNoSequence,
              rows: [
                for (final shot in group.shots)
                  (
                    shotId: shot.id,
                    code: _codeOf(tr, shot),
                    description: _descriptionOf(tr, shot),
                    // The shot being shot says what the banner says of it.
                    status: shot.id == state.liveShot?.id && shot.status == OcptShotStatus.toShoot
                        ? tr.onSetStatusInProgress
                        : ocptShotStatusLabel(tr, shot.status),
                    isShown: shot.id == shownId,
                  ),
              ],
            ),
        ],
        onQueryChanged: (query) => bloc.add(OcptOnSetAllShotsQueryChangedEvent(query: query)),
        onShotOnlyToggled: () => bloc.add(const OcptOnSetAllShotsShotOnlyToggledEvent()),
        onSequenceChosen: (sceneId) =>
            bloc.add(OcptOnSetAllShotsSequenceChosenEvent(sceneId: sceneId)),
        onShotSelected: (shotId) => bloc.add(OcptOnSetAllShotsShotSelectedEvent(shotId: shotId)),
        onClosed: () => bloc.add(const OcptOnSetAllShotsClosedEvent()),
      );
    },
  );

  /// Get the code the line of [shot] opens with.
  String _codeOf(Tr tr, OcptShot shot) => ocptShotCodeLabelOf(tr, shot);

  /// Get what the line of [shot] says after its code: what kind of shot it is, its description
  /// (its framing, the title of a planned sound-only take) and the characters in it.
  String _descriptionOf(Tr tr, OcptShot shot) => [
    if (shot.isSoundOnly) ocptShotSummaryOf(tr, shot) else ocptShotSizeOrNatureOf(tr, shot),
    if (!shot.isSoundOnly) shot.framing,
    shot.characters.join(", "),
  ].where((part) => part.trim().isNotEmpty).join(" · ");
}
