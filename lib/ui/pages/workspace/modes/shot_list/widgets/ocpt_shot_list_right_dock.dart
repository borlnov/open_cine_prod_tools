// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

/// The chrome of the shot list's right dock: a compact tab row (the active tab tinted `primary`
/// with a 2 px underline, the others `onSurfaceVariant`), a trailing × close button, and the
/// active tab's body below.
///
/// Modelled on the screenplay editor's own right dock: both draw their chrome through
/// [OcptRightDockFrame], and each resolves its own labels, so that no tab enum is shared between
/// the two docks, which host different sets of tabs.
class OcptShotListRightDock extends StatelessWidget {
  /// The currently active tab, whose body is shown below the tab row.
  final OcptShotListRightDockTab activeTab;

  /// The built shot inspector, shown when [activeTab] is [OcptShotListRightDockTab.inspector].
  final Widget inspectorChild;

  /// The built metadata panel, shown when [activeTab] is [OcptShotListRightDockTab.metadata].
  final Widget metadataChild;

  /// The built project versions panel, shown when [activeTab] is
  /// [OcptShotListRightDockTab.versions]. The very same widget the screenplay editor's own dock
  /// hosts: a version covers the whole project, not the shot list alone.
  final Widget versionsChild;

  /// The built consistency alerts panel, shown when [activeTab] is
  /// [OcptShotListRightDockTab.alerts] and the project is shared.
  final Widget alertsChild;

  /// The built conflicts panel, shown when [activeTab] is [OcptShotListRightDockTab.conflicts]. The
  /// very same widget every other mode's dock hosts.
  final Widget conflictsChild;

  /// Called with a tab when its label in the tab row is clicked.
  final ValueChanged<OcptShotListRightDockTab> onTabSelected;

  /// Called when the × close button is clicked.
  final VoidCallback onClose;

  /// Class constructor
  const OcptShotListRightDock({
    super.key,
    required this.activeTab,
    required this.inspectorChild,
    required this.metadataChild,
    required this.versionsChild,
    required this.alertsChild,
    required this.conflictsChild,
    required this.onTabSelected,
    required this.onClose,
  });

  /// Build the shot list right dock as a [Column].
  /// Build the shot list right dock as an [OcptRightDockFrame].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptConsistencyBuilder(
      builder: (context, consistency) => OcptConflictsBuilder(
        builder: (context, conflicts) {
          // The alerts tab exists only while the project is shared.
          final tabs = [
            for (final tab in OcptShotListRightDockTab.values)
              if (tab != OcptShotListRightDockTab.alerts ||
                  consistency.hasTabIn(OcptWorkspaceMode.shotList))
                tab,
          ];
          final shownTab = tabs.contains(activeTab) ? activeTab : OcptShotListRightDockTab.versions;

          return OcptRightDockFrame(
            tabs: [
              for (final tab in tabs)
                OcptRightDockTabLabel(
                  label: switch (tab) {
                    OcptShotListRightDockTab.inspector => tr.shotListRightDockInspectorTabLabel,
                    OcptShotListRightDockTab.metadata => tr.shotListRightDockMetadataTabLabel,
                    OcptShotListRightDockTab.alerts => tr.consistencyDockTabLabel,
                    OcptShotListRightDockTab.versions => tr.shotListRightDockVersionsTabLabel,
                    OcptShotListRightDockTab.conflicts => tr.conflictsDockTabLabel,
                  },
                  isActive: shownTab == tab,
                  onTap: () => onTabSelected(tab),
                  badgeCount: tab == OcptShotListRightDockTab.conflicts ? conflicts.openCount : 0,
                  neutralBadgeCount: tab == OcptShotListRightDockTab.alerts
                      ? consistency.countOf(OcptWorkspaceMode.shotList)
                      : 0,
                ),
            ],
            closeTooltip: tr.shotListRightDockCloseTooltip,
            onClose: onClose,
            body: switch (shownTab) {
              OcptShotListRightDockTab.inspector => inspectorChild,
              OcptShotListRightDockTab.metadata => metadataChild,
              OcptShotListRightDockTab.alerts => alertsChild,
              OcptShotListRightDockTab.versions => versionsChild,
              OcptShotListRightDockTab.conflicts => conflictsChild,
            },
          );
        },
      ),
    );
  }
}
