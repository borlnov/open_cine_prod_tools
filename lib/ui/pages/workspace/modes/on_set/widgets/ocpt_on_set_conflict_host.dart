// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';

/// What ties the on-set mode to the conflicts of its objects: a decision waits for what the mode
/// holds unsaved, and an object a conflict is about is brought into view once the mode is loaded —
/// its day followed, and its shot looked at.
class OcptOnSetConflictHost extends StatelessWidget {
  /// The object a conflict is about, to bring into view, or null.
  final OcptObjectRevealRequest? request;

  /// The mode below.
  final Widget child;

  /// Class constructor
  const OcptOnSetConflictHost({super.key, required this.request, required this.child});

  /// Build the host as an [OcptConflictFlusherScope] around an [OcptObjectRevealHost].
  @override
  Widget build(BuildContext context) => OcptConflictFlusherScope(
    flush: context.read<OcptOnSetBloc>().flushAllPendingWrites,
    child: BlocSelector<OcptOnSetBloc, OcptOnSetState, bool>(
      selector: (state) => !state.isLoading,
      builder: (context, isReady) => OcptObjectRevealHost(
        request: request,
        isReady: isReady,
        onReveal: (target) {
          final bloc = context.read<OcptOnSetBloc>();
          final dayIds = bloc.state.schedule?.daysById.keys.toSet() ?? const <String>{};
          String? dayId;
          String? shotId;
          for (final step in target.liveStepsInnermostFirst) {
            switch (step.tableName) {
              case 'shots':
                shotId ??= step.rowId;
              case 'shooting_days' || 'active_shots':
                if (dayIds.contains(step.rowId)) {
                  dayId ??= step.rowId;
                }
            }
          }

          if (dayId != null) {
            bloc.add(OcptOnSetDaySelectedEvent(dayId: dayId));
          }
          if (shotId != null) {
            bloc.add(OcptOnSetShotConsultedEvent(shotId: shotId));
          }
        },
        child: child,
      ),
    ),
  );
}
