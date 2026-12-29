// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_help.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_inspector_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_versions_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

/// The right dock of the production mode: the `Inspector`, `Alerts`, `Versions`, `Help` and
/// `Conflicts` tabs, the alerts only while the project is shared.
class OcptProductionRightDock extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// The tab the dock stores, the inspector being drawn for one it does not offer.
  final OcptProductionRightDockTab storedTab;

  /// Called with the task whose deletion is asked for.
  final ValueChanged<OcptTask>? onTaskDeletionRequested;

  /// Called with the milestone whose deletion is asked for.
  final ValueChanged<OcptMilestone>? onMilestoneDeletionRequested;

  /// Class constructor
  const OcptProductionRightDock({
    super.key,
    required this.state,
    required this.storedTab,
    required this.onTaskDeletionRequested,
    required this.onMilestoneDeletionRequested,
  });

  /// Build the dock as an [OcptRightDockFrame].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final bloc = context.read<OcptProductionBloc>();

    return OcptConsistencyBuilder(
      builder: (context, consistency) => OcptConflictsBuilder(
        builder: (context, conflicts) {
          final tabs = [
            OcptProductionRightDockTab.inspector,
            if (consistency.hasTabIn(OcptWorkspaceMode.production))
              OcptProductionRightDockTab.alerts,
            OcptProductionRightDockTab.versions,
            OcptProductionRightDockTab.help,
            OcptProductionRightDockTab.conflicts,
          ];
          final shownTab = tabs.contains(storedTab)
              ? storedTab
              : OcptProductionRightDockTab.inspector;

          return OcptRightDockFrame(
            tabs: [
              for (final tab in tabs)
                OcptRightDockTabLabel(
                  label: switch (tab) {
                    OcptProductionRightDockTab.alerts => tr.consistencyDockTabLabel,
                    OcptProductionRightDockTab.versions => tr.productionRightDockVersionsTabLabel,
                    OcptProductionRightDockTab.conflicts => tr.conflictsDockTabLabel,
                    OcptProductionRightDockTab.inspector => tr.productionRightDockInspectorTabLabel,
                    OcptProductionRightDockTab.help => tr.productionRightDockHelpTabLabel,
                  },
                  isActive: shownTab == tab,
                  onTap: () => bloc.add(OcptProductionRightDockTabSelectedEvent(tab: tab)),
                  badgeCount: tab == OcptProductionRightDockTab.conflicts ? conflicts.openCount : 0,
                  neutralBadgeCount: tab == OcptProductionRightDockTab.alerts
                      ? consistency.countOf(OcptWorkspaceMode.production)
                      : 0,
                ),
            ],
            closeTooltip: tr.productionRightDockCloseTooltip,
            onClose: () => bloc.add(const OcptProductionRightDockClosedEvent()),
            body: switch (shownTab) {
              OcptProductionRightDockTab.alerts => const OcptConsistencyPanel(
                mode: OcptWorkspaceMode.production,
              ),
              OcptProductionRightDockTab.versions => OcptProductionVersionsView(state: state),
              OcptProductionRightDockTab.conflicts => const OcptConflictsPanel(
                mode: OcptWorkspaceMode.production,
              ),
              OcptProductionRightDockTab.help => OcptProductionHelp(
                view: state.view,
                onModeHelpRequested: () =>
                    context.read<OcptModeHelpBloc>().add(const OcptModeHelpRequestedEvent()),
              ),
              OcptProductionRightDockTab.inspector => OcptProductionInspectorView(
                state: state,
                onTaskDeletionRequested: onTaskDeletionRequested,
                onMilestoneDeletionRequested: onMilestoneDeletionRequested,
              ),
            },
          );
        },
      ),
    );
  }
}
