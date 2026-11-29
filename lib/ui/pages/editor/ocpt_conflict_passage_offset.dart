// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_event.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';

/// Get the offset in [text] of the first character of the passage of [group], the place `Go to the
/// passage` puts the caret: where the passage standing in the text is found, or the line the card
/// was detected at when it is not.
int ocptConflictPassageOffset({required String text, required OcptConflictGroup group}) {
  final span = ocptLocatePassage(
    text: text,
    passage: group.currentText,
    contextBefore: group.contextBefore,
    contextAfter: group.contextAfter,
    hintLine: group.startLine,
  );
  final line = span?.start ?? group.startLine;
  var offset = 0;
  for (final lineText in text.split('\n').take(line)) {
    offset += lineText.length + 1;
  }

  return offset > text.length ? text.length : offset;
}

/// Lands the screenplay on the passage of the conflict its page was opened for, once the text is
/// loaded, and tells the workspace the request was taken into account so it applies once: coming
/// back to the screenplay later opens it on its own default. A card that is gone (decided and no
/// longer shown) leaves the caret where it is.
class OcptConflictReveal {
  /// The request the page was opened with, or null.
  final OcptScreenplayRevealRequest? request;

  /// Whether the request was taken into account.
  bool _isHandled = false;

  /// Class constructor
  OcptConflictReveal(this.request);

  /// Take the request into account when [state] holds the loaded text, and only once.
  void applyWhenLoaded(BuildContext context, OcptEditorState state) {
    final reveal = request;
    if (reveal == null || _isHandled || state.isLoading) {
      return;
    }

    _isHandled = true;
    final group = ocptMaybeConflictsBloc(context)?.state.groups
        .where((card) => card.rowIds.contains(reveal.conflictId))
        .firstOrNull;
    if (group != null) {
      context.read<OcptEditorBloc>().add(
        OcptEditorSceneJumpRequestedEvent(
          charOffset: ocptConflictPassageOffset(text: state.text, group: group),
        ),
      );
    }

    context.read<OcptWorkspaceBloc>().add(const OcptWorkspaceRevealRequestConsumedEvent());
  }
}
