// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The timeline view of the production mode, so far the plan's rows as a list: the groups by
/// milestone date, and their tasks.
class OcptProductionTimelineView extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// Called with the id of the task tapped.
  final ValueChanged<String> onTaskSelected;

  /// Called with the id of the milestone tapped.
  final ValueChanged<String> onMilestoneSelected;

  /// Class constructor
  const OcptProductionTimelineView({
    super.key,
    required this.state,
    required this.onTaskSelected,
    required this.onMilestoneSelected,
  });

  /// Build the timeline as a [ListView].
  @override
  Widget build(BuildContext context) {
    final rows = ocptProductionRows(
      plan: state.plan,
      filter: state.filter,
      collapsedMilestoneIds: const {},
    );
    final tr = Tr.of(context);

    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) => switch (rows[index]) {
        OcptProductionMilestoneRow(:final milestone) => ListTile(
          dense: true,
          title: Text(
            milestone == null
                ? tr.productionNoMilestoneGroup
                : ocptMilestoneNameLabel(tr, milestone),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          onTap: milestone == null ? null : () => onMilestoneSelected(milestone.id),
        ),
        OcptProductionTaskRow(:final task) => ListTile(
          dense: true,
          contentPadding: const EdgeInsets.only(left: 32, right: 16),
          title: Text(ocptTaskTitleLabel(tr, task), maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => onTaskSelected(task.id),
        ),
      },
    );
  }
}
