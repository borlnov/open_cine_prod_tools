// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_status_bar.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The share of the window the next milestone may take in the status band.
const double _ocptProductionNextMilestoneShare = 0.45;

/// The status band of the production mode: the late tasks in red, the tasks and the finished ones,
/// and the next milestone with how far it is.
class OcptProductionStatusBar extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// Class constructor
  const OcptProductionStatusBar({super.key, required this.state});

  /// Build the status band as an [OcptWorkspaceStatusBar].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final milestone = state.nextMilestone;
    final next = milestone == null
        ? tr.productionStatsNoNextMilestone
        : tr.productionStatsNextMilestone(
            ocptDaysBetween(state.today, milestone.date),
            ocptMilestoneNameLabel(tr, milestone),
          );
    final lateCount = state.lateCount;

    return OcptWorkspaceStatusBar(
      alertCounter: lateCount == 0 ? null : tr.productionStatsLate(lateCount),
      counters: [
        tr.productionStatsTasks(state.plan.tasks.length),
        tr.productionStatsDone(state.doneCount),
      ],
      nonDroppableCount: 1,
      trailingText: next,
      trailing: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * _ocptProductionNextMilestoneShare,
        ),
        child: Text(
          next,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ),
    );
  }
}
