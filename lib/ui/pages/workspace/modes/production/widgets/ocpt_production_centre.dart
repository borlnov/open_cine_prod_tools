// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_empty_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_new_menu.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_floating_add_button.dart';

/// The shell's centre of the production mode: the header, then the plan in the view picked, or the
/// invitation of an empty plan. At a compact width `New` floats over it.
class OcptProductionCentre extends StatelessWidget {
  /// The key keeping the state of the central view wherever the centre is laid out.
  final GlobalKey viewKey;

  /// The mode's state.
  final OcptProductionState state;

  /// Whether the centre is laid out at a compact width.
  final bool isCompact;

  /// Asks for a new task, or null under a read-only preview.
  final VoidCallback? onTaskCreationRequested;

  /// Asks for a new milestone, or null under a read-only preview.
  final VoidCallback? onMilestoneCreationRequested;

  /// Class constructor
  const OcptProductionCentre({
    super.key,
    required this.viewKey,
    required this.state,
    required this.isCompact,
    required this.onTaskCreationRequested,
    required this.onMilestoneCreationRequested,
  });

  /// Build the production centre as an [OcptWorkspaceFloatingAddButton].
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OcptProductionBloc>();
    final tr = Tr.of(context);
    final onTask = onTaskCreationRequested;
    final onMilestone = onMilestoneCreationRequested;
    final isEmpty = state.plan.milestones.isEmpty && state.plan.tasks.isEmpty;

    void selectTask(String taskId) => bloc.add(OcptProductionTaskSelectedEvent(taskId: taskId));

    return OcptWorkspaceFloatingAddButton(
      isVisible: isCompact,
      iconOnly: true,
      icon: Icons.add,
      label: tr.productionNewAction,
      onPressed: onTask,
      menuChildren: onTask == null || onMilestone == null
          ? null
          : ocptProductionNewMenuEntries(
              tr,
              onTaskCreationRequested: onTask,
              onMilestoneCreationRequested: onMilestone,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OcptProductionHeader(
            view: state.view,
            dayWidth: state.dayWidth,
            filter: state.filter,
            assignees: state.assignees,
            onViewSelected: (view) => bloc.add(OcptProductionViewSelectedEvent(view: view)),
            onDayWidthSelected: (dayWidth) =>
                bloc.add(OcptProductionDayWidthSelectedEvent(dayWidth: dayWidth)),
            onTodayRequested: () => bloc.add(const OcptProductionTodayRequestedEvent()),
            onFilterSelected: (filter) =>
                bloc.add(OcptProductionFilterSelectedEvent(filter: filter)),
            onTaskCreationRequested: onTask,
            onMilestoneCreationRequested: onMilestone,
            isCompact: isCompact,
          ),
          Expanded(
            child: KeyedSubtree(
              key: viewKey,
              child: isEmpty
                  ? OcptProductionEmptyPlan(
                      onTaskCreationRequested: onTask,
                      onMilestoneCreationRequested: onMilestone,
                    )
                  : switch (state.view) {
                      OcptProductionView.timeline => OcptProductionTimelineView(
                        state: state,
                        isCompact: isCompact,
                        onTaskSelected: selectTask,
                        onMilestoneSelected: (milestoneId) => bloc.add(
                          OcptProductionMilestoneSelectedEvent(milestoneId: milestoneId),
                        ),
                      ),
                      OcptProductionView.board => OcptProductionBoardView(
                        state: state,
                        onTaskSelected: selectTask,
                      ),
                    },
            ),
          ),
        ],
      ),
    );
  }
}
