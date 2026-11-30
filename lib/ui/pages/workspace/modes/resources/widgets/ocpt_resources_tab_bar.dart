// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_conflict_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The four-tab segmented control at the top of the resources mode's left dock: a rounded strip
/// over `surfaceContainerLowest`, each tab sharing the strip's width equally, the active one
/// tinted `primary` over a soft wash.
///
/// All four tabs are always selectable: a disabled strip would read as a bug, exactly the reasoning
/// `OcptWorkspaceModeSwitcher` follows for its own modes.
class OcptResourcesTabBar extends StatelessWidget {
  /// The currently active tab.
  final OcptResourcesTab activeTab;

  /// Called with the tab tapped.
  final ValueChanged<OcptResourcesTab> onTabSelected;

  /// Class constructor
  const OcptResourcesTabBar({super.key, required this.activeTab, required this.onTabSelected});

  /// Build the resources tab bar as a [Padding].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
        ),
        child: OcptConflictsBuilder(
          builder: (context, state) {
            final tabsInConflict = ocptResourcesTabsInConflict(
              state.openFieldCards,
              state.fieldContext.places,
            );

            return Row(
              children: [
                for (final tab in OcptResourcesTab.values)
                  Expanded(
                    child: _OcptResourcesTabEntry(
                      label: ocptResourcesTabLabel(Tr.of(context), tab),
                      isActive: tab == activeTab,
                      hasConflict: tabsInConflict.contains(tab),
                      onTap: () => onTabSelected(tab),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One clickable entry of [OcptResourcesTabBar].
class _OcptResourcesTabEntry extends StatelessWidget {
  /// The tab's display name.
  final String label;

  /// Whether this is the currently active tab.
  final bool isActive;

  /// Whether an object of this tab has an open conflict, which a dot after the label tells.
  final bool hasConflict;

  /// Called when this entry is tapped.
  final VoidCallback onTap;

  /// Class constructor
  const _OcptResourcesTabEntry({
    required this.label,
    required this.isActive,
    required this.hasConflict,
    required this.onTap,
  });

  /// Build the resources tab entry as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isActive ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: isActive
              ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // The dot sits over the corner of the tab, so that it never takes room from the label.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (hasConflict)
              Positioned(
                top: 0,
                right: 3,
                child: Tooltip(
                  message: Tr.of(context).conflictTabMarkTooltip,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: ocptWarningColor(context),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
