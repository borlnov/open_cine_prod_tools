// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// Get [mode]'s short label: the one shown under its icon in the mode switcher and the base text of
/// its tooltip there, reused by the presence indicator's popover to name a peer's current mode so
/// the two never disagree about what a mode is called.
String ocptWorkspaceModeLabel(Tr tr, OcptWorkspaceMode mode) => switch (mode) {
  OcptWorkspaceMode.screenplay => tr.workspaceModeScreenplay,
  OcptWorkspaceMode.breakdown => tr.workspaceModeBreakdown,
  OcptWorkspaceMode.shotList => tr.workspaceModeShotList,
  OcptWorkspaceMode.resources => tr.workspaceModeResources,
  OcptWorkspaceMode.schedule => tr.workspaceModeSchedule,
  OcptWorkspaceMode.onSet => tr.workspaceModeOnSet,
  OcptWorkspaceMode.budget => tr.workspaceModeBudget,
  OcptWorkspaceMode.production => tr.workspaceModeProduction,
};

/// The height given to the label of an entry at the system's usual text size.
const _labelHeight = 16.0;

/// One clickable entry choosing a mode, or `More`: icon over label, the active one tinted
/// `primary` over a soft wash, the others `onSurfaceVariant` over transparent.
///
/// It fills the width its parent gives it. A label too long for that width, or too tall for the
/// entry, shrinks rather than being cut.
class OcptWorkspaceModeEntry extends StatelessWidget {
  /// The mode this entry represents, or null for the `More` entry.
  final OcptWorkspaceMode? mode;

  /// Whether the entry is the currently active one.
  final bool isActive;

  /// Whether tapping the entry opens the other modes rather than [mode]. Its tooltip says so when
  /// it carries the name of a mode.
  final bool opensOtherModes;

  /// Whether the entry shows its label under the icon. When false the entry is icon-only, its label
  /// carried by the tooltip alone.
  final bool showLabel;

  /// How many conflicts wait for a decision behind this entry, shown as a dot on its icon when
  /// above zero.
  final int openConflictCount;

  /// Called when this entry is tapped.
  final VoidCallback onTap;

  /// Class constructor
  const OcptWorkspaceModeEntry({
    super.key,
    required this.mode,
    required this.isActive,
    required this.onTap,
    this.opensOtherModes = false,
    this.showLabel = true,
    this.openConflictCount = 0,
  });

  /// Build the workspace mode entry as a [Tooltip].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final color = isActive ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    final mode = this.mode;
    final label = mode == null ? tr.workspaceModeMore : ocptWorkspaceModeLabel(tr, mode);
    final baseTooltip = (mode?.isImplemented ?? true)
        ? label
        : tr.workspaceModeComingSoonTooltip(label);
    final tooltip = [
      baseTooltip,
      if (opensOtherModes && mode != null) tr.workspaceModeOtherModesTitle,
      if (openConflictCount > 0) tr.conflictsModeDotTooltip(openConflictCount),
    ].join(' · ');

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        mouseCursor: ocpt_theme.ocptClickableCursor,
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: isActive
                ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _OcptWorkspaceModeIcon(
                mode: mode,
                color: color,
                hasOpenConflicts: openConflictCount > 0,
              ),
              if (showLabel) ...[
                const SizedBox(height: 4),
                // As high for every entry, so that a shrunk label leaves its icon in line.
                Flexible(
                  child: SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(_labelHeight),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(color: color),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Get the icon shown above [mode]'s label.
IconData ocptWorkspaceModeIcon(OcptWorkspaceMode mode) => switch (mode) {
  OcptWorkspaceMode.screenplay => Icons.description_outlined,
  OcptWorkspaceMode.breakdown => Icons.fact_check_outlined,
  OcptWorkspaceMode.shotList => Icons.movie_filter_outlined,
  OcptWorkspaceMode.resources => Icons.groups_outlined,
  OcptWorkspaceMode.schedule => Icons.calendar_month_outlined,
  OcptWorkspaceMode.onSet => Icons.videocam_outlined,
  OcptWorkspaceMode.budget => Icons.payments_outlined,
  OcptWorkspaceMode.production => Icons.checklist_outlined,
};

/// The icon of a mode switcher entry, carrying a small "coming soon" corner marker for a mode
/// that isn't implemented yet.
class _OcptWorkspaceModeIcon extends StatelessWidget {
  /// The mode this icon represents, or null for the `More` entry.
  final OcptWorkspaceMode? mode;

  /// The icon's color, matching the entry's active/inactive state.
  final Color color;

  /// Whether the mode has an open conflict, which adds a dot at the icon's corner.
  final bool hasOpenConflicts;

  /// Class constructor
  const _OcptWorkspaceModeIcon({
    required this.mode,
    required this.color,
    required this.hasOpenConflicts,
  });

  /// Build the workspace mode icon as a [Stack].
  @override
  Widget build(BuildContext context) {
    final mode = this.mode;
    final isImplemented = mode?.isImplemented ?? true;
    final icon = Icon(
      mode == null ? Icons.more_horiz : ocptWorkspaceModeIcon(mode),
      size: 22,
      color: color,
    );
    if (isImplemented && !hasOpenConflicts) {
      return icon;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        if (!isImplemented)
          Positioned(
            top: -4,
            right: -4,
            child: Icon(
              Icons.schedule,
              size: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        if (hasOpenConflicts)
          Positioned(
            top: -2,
            right: -4,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: ocptWarningColor(context), shape: BoxShape.circle),
            ),
          ),
      ],
    );
  }
}
