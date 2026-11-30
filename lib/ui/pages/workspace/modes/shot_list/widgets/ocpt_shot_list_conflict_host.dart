// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shot_list_conflict_reveal.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/events/shot_list_workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';

/// What ties the shot list to the conflicts of its objects: a decision waits for what the mode
/// holds unsaved, and an object a conflict is about is brought into view (its sequence, shot, view
/// and floor plan set selected) once the mode is loaded.
class OcptShotListConflictHost extends StatelessWidget {
  /// The object a conflict is about, to bring into view, or null.
  final OcptObjectRevealRequest? request;

  /// The mode below.
  final Widget child;

  /// Class constructor
  const OcptShotListConflictHost({super.key, required this.request, required this.child});

  /// Build the host as an [OcptConflictFlusherScope] around an [OcptObjectRevealHost].
  @override
  Widget build(BuildContext context) => OcptConflictFlusherScope(
    flush: context.read<OcptShotListBloc>().flushAllPendingWrites,
    child: BlocSelector<OcptShotListBloc, OcptShotListState, bool>(
      selector: (state) => !state.isLoading,
      builder: (context, isReady) => OcptObjectRevealHost(
        request: request,
        isReady: isReady,
        onReveal: (target) => _reveal(context.read<OcptShotListBloc>(), target),
        child: child,
      ),
    ),
  );

  /// Select what [request] names, in the order the selections depend on one another.
  Future<void> _reveal(OcptShotListBloc bloc, OcptConflictGoToRequest request) async {
    final state = bloc.state;
    final target = ocptShotListObjectTargetOf(
      request: request,
      sequences: state.sequences,
      floorPlanSnapshot: state.floorPlanSnapshot,
      currentSequenceId: state.selectedSequenceId,
    );
    if (target == null) {
      return;
    }

    final shotId = target.shotId;
    await bloc.addAndWait(
      shotId == null
          ? OcptShotListSequenceSelectedEvent(sequenceId: target.sequenceId)
          : OcptShotListShotSelectedEvent(shotId: shotId),
    );
    final setId = target.setId;
    if (setId != null) {
      await bloc.addAndWait(OcptShotListSetSelectedEvent(setId: setId));
    }
    final view = target.view;
    if (view != null) {
      bloc.addUnlessClosing(OcptShotListCentreViewSelectedEvent(view: view));
    }
  }
}
