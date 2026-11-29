// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

/// The chrome of the resources mode's right dock: the shot list's own tab row chrome, with its two
/// tabs ([OcptResourcesRightDockTab.versions] and [OcptResourcesRightDockTab.conflicts] — see
/// [OcptResourcesRightDockTab] for why the dock exists at all with no inspector), a trailing ×
/// close button, and the active tab's body underneath.
class OcptResourcesRightDock extends StatelessWidget {
  /// The currently active tab, whose body is shown below the tab row.
  final OcptResourcesRightDockTab activeTab;

  /// The built project versions panel.
  final Widget versionsChild;

  /// The built conflicts panel, the same widget every other mode's dock hosts.
  final Widget conflictsChild;

  /// Called with a tab when its label in the tab row is clicked.
  final ValueChanged<OcptResourcesRightDockTab> onTabSelected;

  /// Called when the × close button is clicked.
  final VoidCallback onClose;

  /// Class constructor
  const OcptResourcesRightDock({
    super.key,
    required this.activeTab,
    required this.versionsChild,
    required this.conflictsChild,
    required this.onTabSelected,
    required this.onClose,
  });

  /// Build the resources right dock as an [OcptRightDockFrame].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptConflictsBuilder(
      builder: (context, conflicts) => OcptRightDockFrame(
        tabs: [
          for (final tab in OcptResourcesRightDockTab.values)
            OcptRightDockTabLabel(
              label: switch (tab) {
                OcptResourcesRightDockTab.versions => tr.resourcesRightDockVersionsTabLabel,
                OcptResourcesRightDockTab.conflicts => tr.conflictsDockTabLabel,
              },
              isActive: activeTab == tab,
              onTap: () => onTabSelected(tab),
              badgeCount: tab == OcptResourcesRightDockTab.conflicts ? conflicts.openCount : 0,
            ),
        ],
        closeTooltip: tr.resourcesRightDockCloseTooltip,
        onClose: onClose,
        body: switch (activeTab) {
          OcptResourcesRightDockTab.versions => versionsChild,
          OcptResourcesRightDockTab.conflicts => conflictsChild,
        },
      ),
    );
  }
}
