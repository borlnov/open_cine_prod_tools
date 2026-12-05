// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_conflict_reveal.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/events/breakdown_selection_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';

/// What ties the breakdown to the conflicts of its objects: a decision waits for what the mode
/// holds unsaved, and an object a conflict is about is brought into view (its scene selected, its
/// sheet shown) once the mode is loaded.
class OcptBreakdownConflictHost extends StatelessWidget {
  /// The object a conflict is about, to bring into view, or null.
  final OcptObjectRevealRequest? request;

  /// The mode below.
  final Widget child;

  /// Class constructor
  const OcptBreakdownConflictHost({super.key, required this.request, required this.child});

  /// Build the host as an [OcptConflictFlusherScope] around an [OcptObjectRevealHost].
  @override
  Widget build(BuildContext context) => OcptConflictFlusherScope(
    flush: context.read<OcptBreakdownBloc>().flushAllPendingWrites,
    child: BlocSelector<OcptBreakdownBloc, OcptBreakdownState, bool>(
      selector: (state) => !state.isLoading,
      builder: (context, isReady) => OcptObjectRevealHost(
        request: request,
        isReady: isReady,
        onReveal: (target) {
          final bloc = context.read<OcptBreakdownBloc>();
          final sceneId = ocptBreakdownSceneIdOf(target, {
            for (final scene in bloc.state.scenes) scene.id,
          });
          if (sceneId != null) {
            bloc.add(OcptBreakdownSceneHeadingSelectedEvent(sceneId: sceneId));
          }
        },
        child: child,
      ),
    ),
  );
}
