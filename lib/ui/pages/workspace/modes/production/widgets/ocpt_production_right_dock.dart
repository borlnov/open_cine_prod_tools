// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_inspector_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_versions_view.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

/// The tabs the dock offers today, those with something to show.
const List<OcptProductionRightDockTab> _ocptProductionDockTabs = [
  OcptProductionRightDockTab.inspector,
  OcptProductionRightDockTab.versions,
];

/// The right dock of the production mode: the `Inspector` and `Versions` tabs.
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
    final shownTab = _ocptProductionDockTabs.contains(storedTab)
        ? storedTab
        : OcptProductionRightDockTab.inspector;

    return OcptRightDockFrame(
      tabs: [
        for (final tab in _ocptProductionDockTabs)
          OcptRightDockTabLabel(
            label: tab == OcptProductionRightDockTab.versions
                ? tr.productionRightDockVersionsTabLabel
                : tr.productionRightDockInspectorTabLabel,
            isActive: shownTab == tab,
            onTap: () => bloc.add(OcptProductionRightDockTabSelectedEvent(tab: tab)),
          ),
      ],
      closeTooltip: tr.productionRightDockCloseTooltip,
      onClose: () => bloc.add(const OcptProductionRightDockClosedEvent()),
      body: shownTab == OcptProductionRightDockTab.versions
          ? OcptProductionVersionsView(state: state)
          : OcptProductionInspectorView(
              state: state,
              onTaskDeletionRequested: onTaskDeletionRequested,
              onMilestoneDeletionRequested: onMilestoneDeletionRequested,
            ),
    );
  }
}
