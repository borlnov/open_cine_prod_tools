// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_schedule_conflict_reveal.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_centre_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/events/schedule_selection_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/events/schedule_workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';

/// What ties the schedule to the conflicts of its objects: a decision waits for what the mode holds
/// unsaved, and an object a conflict is about is brought into view (its day, and its block,
/// selected, the day view opened for what that view shows) once the mode is loaded.
class OcptScheduleConflictHost extends StatelessWidget {
  /// The object a conflict is about, to bring into view, or null.
  final OcptObjectRevealRequest? request;

  /// The mode below.
  final Widget child;

  /// Class constructor
  const OcptScheduleConflictHost({super.key, required this.request, required this.child});

  /// Build the host as an [OcptConflictFlusherScope] around an [OcptObjectRevealHost].
  @override
  Widget build(BuildContext context) => OcptConflictFlusherScope(
    flush: context.read<OcptScheduleBloc>().flushAllPendingWrites,
    child: BlocSelector<OcptScheduleBloc, OcptScheduleState, bool>(
      selector: (state) => !state.isLoading,
      builder: (context, isReady) => OcptObjectRevealHost(
        request: request,
        isReady: isReady,
        onReveal: (target) {
          final bloc = context.read<OcptScheduleBloc>();
          final resolved = ocptScheduleObjectTargetOf(target, bloc.state.daysById.keys.toSet());
          if (resolved == null) {
            return;
          }

          final blockId = resolved.blockId;
          bloc.add(
            blockId == null
                ? OcptScheduleDaySelectedEvent(dayId: resolved.dayId)
                : OcptScheduleBlockSelectedEvent(blockId: blockId, dayId: resolved.dayId),
          );
          bloc.add(
            const OcptScheduleRightDockTabSelectedEvent(tab: OcptScheduleRightDockTab.inspector),
          );
          if (resolved.isInDayView) {
            bloc.add(const OcptScheduleCentreViewSelectedEvent(view: OcptScheduleCentreView.day));
          }
        },
        child: child,
      ),
    ),
  );
}
