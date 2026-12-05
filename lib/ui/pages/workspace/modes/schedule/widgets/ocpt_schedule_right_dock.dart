// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

/// The chrome of the schedule mode's right dock: a compact tab row, a trailing × close button, and
/// the active tab's body below — the exact mirror of `OcptBreakdownRightDock`, reduced to the
/// three tabs [OcptScheduleRightDockTab] carries.
class OcptScheduleRightDock extends StatelessWidget {
  /// The currently active tab, whose body is shown below the tab row.
  final OcptScheduleRightDockTab activeTab;

  /// The built inspector — the selected block's own read-out, or the selected day's own — shown
  /// when [activeTab] is [OcptScheduleRightDockTab.inspector].
  final Widget inspectorChild;

  /// The built convocations panel, shown when [activeTab] is
  /// [OcptScheduleRightDockTab.convocations].
  final Widget convocationsChild;

  /// The built alerts panel, shown when [activeTab] is [OcptScheduleRightDockTab.alerts].
  final Widget alertsChild;

  /// The built project versions panel, shown when [activeTab] is
  /// [OcptScheduleRightDockTab.versions].
  final Widget versionsChild;

  /// The built conflicts panel, shown when [activeTab] is [OcptScheduleRightDockTab.conflicts]. The
  /// very same widget every other mode's dock hosts.
  final Widget conflictsChild;

  /// Called with a tab when its label in the tab row is clicked.
  final ValueChanged<OcptScheduleRightDockTab> onTabSelected;

  /// Called when the × close button is clicked.
  final VoidCallback onClose;

  /// Class constructor
  const OcptScheduleRightDock({
    super.key,
    required this.activeTab,
    required this.inspectorChild,
    required this.convocationsChild,
    required this.alertsChild,
    required this.versionsChild,
    required this.conflictsChild,
    required this.onTabSelected,
    required this.onClose,
  });

  /// Build the schedule right dock as a [Column].
  /// Build the schedule right dock as an [OcptRightDockFrame].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptConflictsBuilder(
      builder: (context, conflicts) => OcptRightDockFrame(
        tabs: [
          for (final tab in OcptScheduleRightDockTab.values)
            OcptRightDockTabLabel(
              label: switch (tab) {
                OcptScheduleRightDockTab.inspector => tr.scheduleRightDockInspectorTabLabel,
                OcptScheduleRightDockTab.convocations => tr.scheduleRightDockConvocationsTabLabel,
                OcptScheduleRightDockTab.alerts => tr.scheduleRightDockAlertsTabLabel,
                OcptScheduleRightDockTab.versions => tr.scheduleRightDockVersionsTabLabel,
                OcptScheduleRightDockTab.conflicts => tr.conflictsDockTabLabel,
              },
              isActive: activeTab == tab,
              onTap: () => onTabSelected(tab),
              badgeCount: tab == OcptScheduleRightDockTab.conflicts ? conflicts.openCount : 0,
            ),
        ],
        closeTooltip: tr.scheduleRightDockCloseTooltip,
        onClose: onClose,
        body: switch (activeTab) {
          OcptScheduleRightDockTab.inspector => inspectorChild,
          OcptScheduleRightDockTab.convocations => convocationsChild,
          OcptScheduleRightDockTab.alerts => alertsChild,
          OcptScheduleRightDockTab.versions => versionsChild,
          OcptScheduleRightDockTab.conflicts => conflictsChild,
        },
      ),
    );
  }
}
