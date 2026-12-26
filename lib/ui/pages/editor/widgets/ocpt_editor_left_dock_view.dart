// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_event.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_state.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_scene_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_drawer_scope.dart';

/// The screenplay mode's left dock, the shell's `leftPanel`: an [OcptEditorScenePanel] wired to the
/// mode bloc, marking the scenes a conflict is open on.
class OcptEditorLeftDockView extends StatelessWidget {
  /// The mode's state, which the scenes and the current line are read from.
  final OcptEditorState state;

  /// The id of the episode on screen, whose open conflicts mark their scenes, or null.
  final String? selectedEpisodeId;

  /// Class constructor
  const OcptEditorLeftDockView({super.key, required this.state, required this.selectedEpisodeId});

  /// Build the editor left dock view as an [OcptConflictsBuilder] over the scene panel.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, conflicts) => OcptEditorScenePanel(
      scenes: state.scenes,
      currentLine: state.currentLine,
      conflictedSceneIndexes: {
        for (final group in conflicts.openGroupsOfScreenplay(selectedEpisodeId))
          if (group.sceneNumber > 0) group.sceneNumber - 1,
      },
      onSceneSelected: (charOffset) {
        context.read<OcptEditorBloc>().add(
          OcptEditorSceneJumpRequestedEvent(charOffset: charOffset),
        );
        OcptWorkspaceDrawerScope.entryPicked(context);
      },
    ),
  );
}
