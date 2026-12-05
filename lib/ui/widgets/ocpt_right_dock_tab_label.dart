// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// One clickable label of a right dock's tab row: the active tab tinted `primary` with a 2 px
/// underline below it, the others `onSurfaceVariant` with no underline.
class OcptRightDockTabLabel extends StatelessWidget {
  /// The tab's display name.
  final String label;

  /// Whether this is the currently active tab.
  final bool isActive;

  /// Called when this label is clicked.
  final VoidCallback onTap;

  /// How many items wait on this tab, shown as a small count beside the label, or zero for none.
  final int badgeCount;

  /// How many items a tab that is no cause for alarm holds, shown as a small neutral count beside
  /// the label (the consistency alerts, which are never counted with the conflicts), or zero for
  /// none. Ignored while [badgeCount] shows.
  final int neutralBadgeCount;

  /// Class constructor
  const OcptRightDockTabLabel({
    super.key,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.badgeCount = 0,
    this.neutralBadgeCount = 0,
  });

  /// Build the right dock tab label as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isActive ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: theme.textTheme.labelSmall?.copyWith(color: color)),
                const SizedBox(height: 4),
                Container(
                  height: 2,
                  width: 32,
                  color: isActive ? theme.colorScheme.primary : Colors.transparent,
                ),
              ],
            ),
            if (badgeCount <= 0 && neutralBadgeCount > 0) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
                ),
                child: Text(
                  '$neutralBadgeCount',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            if (badgeCount > 0) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: ocptWarningColor(context),
                  borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
                ),
                child: Text(
                  '$badgeCount',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.surface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
