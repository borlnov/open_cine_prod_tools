// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_drawer_scope.dart';

/// The sequence tree, the shell's `leftPanel`: an [OcptShotListSequencePanel] wired to the mode
/// bloc, which the mode only draws while the panel is visible.
///
/// `+ Shot` is wired only when the selected sequence is a real screenplay scene: the orphan
/// group is where shots land when their scene disappears, never where new ones are authored.
/// Neither it nor the orphan group's delete buttons are wired at all while a version is being
/// previewed: the tree is then a way of reading that version, not of changing it. Deleting an
/// orphaned shot is only *asked*, through [onOrphanedShotDeleteRequested]: the mode owns the
/// confirmation dialog.
class OcptShotListSequenceDock extends StatelessWidget {
  /// The mode's state, which the sequences and the selections are read from.
  final OcptShotListState state;

  /// Called with the id of the orphaned shot the user asked to delete.
  final ValueChanged<String> onOrphanedShotDeleteRequested;

  /// Class constructor
  const OcptShotListSequenceDock({
    super.key,
    required this.state,
    required this.onOrphanedShotDeleteRequested,
  });

  /// Build the shot list sequence dock as an [OcptShotListSequencePanel].
  @override
  Widget build(BuildContext context) => OcptShotListSequencePanel(
    sequences: state.sequences,
    totalShotCount: state.totalShotCount,
    selectedSequenceId: state.selectedSequenceId,
    selectedShotId: state.selectedShotId,
    onSequenceSelected: (sequenceId) =>
        _pick(context, OcptShotListSequenceSelectedEvent(sequenceId: sequenceId)),
    onShotSelected: (shotId) => _pick(context, OcptShotListShotSelectedEvent(shotId: shotId)),
    onShotCreated: state.selectedSequence is OcptSceneShotSequence && !state.isPreviewingVersion
        ? () => _pick(context, const OcptShotListShotCreationRequestedEvent())
        : null,
    onSoundOnlyCreated:
        state.selectedSequence is OcptSceneShotSequence && !state.isPreviewingVersion
        ? () => _pick(
            context,
            const OcptShotListShotCreationRequestedEvent(soundOnlyKind: OcptSoundOnlyKind.ambience),
          )
        : null,
    onOrphanedShotDeleted: state.isPreviewingVersion ? null : onOrphanedShotDeleteRequested,
  );

  /// Dispatch [event], a choice made in the tree, then close the phone drawer the tree is in.
  void _pick(BuildContext context, OcptShotListEvent event) {
    context.read<OcptShotListBloc>().add(event);
    OcptWorkspaceDrawerScope.entryPicked(context);
  }
}
