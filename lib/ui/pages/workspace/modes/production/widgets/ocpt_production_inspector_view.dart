// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_empty_mode.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The inspector of the production mode: the name of what is selected, or an invitation to select.
class OcptProductionInspectorView extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// Class constructor
  const OcptProductionInspectorView({super.key, required this.state});

  /// Build the inspector.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final task = state.selectedTask;
    final milestone = state.selectedMilestone;
    final name = task != null
        ? ocptTaskTitleLabel(tr, task)
        : (milestone == null ? null : ocptMilestoneNameLabel(tr, milestone));

    if (name == null) {
      return OcptWorkspaceEmptyMode(
        icon: Icons.checklist_outlined,
        message: tr.productionInspectorEmptyMessage,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Text(name, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}
