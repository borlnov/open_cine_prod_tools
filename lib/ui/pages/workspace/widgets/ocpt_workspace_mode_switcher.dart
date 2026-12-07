// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The width of one mode entry with its label, wide enough for the longest one without wrapping.
const _entryWidth = 110.0;

/// The widest one mode entry gets once the band drops its labels for icons alone, wide enough for
/// the tapped icon and its active wash without crowding its neighbours.
///
/// A row too narrow for every entry at this width shares what it has between them instead, which
/// is what keeps seven entries inside a 360 px phone (about 51 px each, above the 48 px a finger
/// needs).
const _iconOnlyEntryWidth = 56.0;

/// The persistent bottom band choosing which production mode fills the rest of the window: one
/// entry per [OcptWorkspaceMode], icon over label, the active one tinted `primary` over a soft
/// wash, the others `onSurfaceVariant` over transparent.
///
/// Every mode is selectable (decision: a disabled bar reads as a bug). The "coming soon" corner
/// marker [_OcptWorkspaceModeIcon] carries is dormant rather than removed:
/// [OcptWorkspaceMode.isImplemented] stays an explicit, extensible check rather than a bare `true`
/// for exactly this reason, so a mode added ahead of its own content finds the marker already wired
/// rather than having to reinvent it.
///
/// The band drops its labels for icons alone once the row is too narrow for the full labelled band
/// (`OcptWorkspaceMode.values.length * _entryWidth`), so every mode stays reachable on a phone
/// instead of overflowing; each entry keeps its label as its tooltip. The icon-only entries share
/// the row between them, never wider than [_iconOnlyEntryWidth]. This is a pure width reduction,
/// so the widget stays presentational and reads no platform.
class OcptWorkspaceModeSwitcher extends StatelessWidget {
  /// The currently active mode.
  final OcptWorkspaceMode activeMode;

  /// Called with the mode the user tapped.
  final ValueChanged<OcptWorkspaceMode> onModeSelected;

  /// How many conflicts wait for a decision in each mode: a mode with at least one gets a dot.
  final Map<OcptWorkspaceMode, int> openConflictCounts;

  /// Class constructor
  const OcptWorkspaceModeSwitcher({
    super.key,
    required this.activeMode,
    required this.onModeSelected,
    this.openConflictCounts = const {},
  });

  /// Build the workspace mode switcher as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelledBandWidth = OcptWorkspaceMode.values.length * _entryWidth;

    return Container(
      height: ocpt_theme.ocptModeSwitcherHeight,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showLabel = constraints.maxWidth >= labelledBandWidth;
          final entryWidth = showLabel
              ? _entryWidth
              : math.min(
                  _iconOnlyEntryWidth,
                  constraints.maxWidth / OcptWorkspaceMode.values.length,
                );

          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final mode in OcptWorkspaceMode.values)
                _OcptWorkspaceModeEntry(
                  mode: mode,
                  isActive: mode == activeMode,
                  showLabel: showLabel,
                  width: entryWidth,
                  openConflictCount: openConflictCounts[mode] ?? 0,
                  onTap: () => onModeSelected(mode),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Get [mode]'s short label — the one shown under its icon in the mode switcher, used as its
/// tooltip
/// base text there, and reused by the presence indicator's popover to name a peer's current mode
/// so the two never disagree about what a mode is called.
String ocptWorkspaceModeLabel(Tr tr, OcptWorkspaceMode mode) => switch (mode) {
  OcptWorkspaceMode.screenplay => tr.workspaceModeScreenplay,
  OcptWorkspaceMode.breakdown => tr.workspaceModeBreakdown,
  OcptWorkspaceMode.shotList => tr.workspaceModeShotList,
  OcptWorkspaceMode.resources => tr.workspaceModeResources,
  OcptWorkspaceMode.schedule => tr.workspaceModeSchedule,
  OcptWorkspaceMode.onSet => tr.workspaceModeOnSet,
  OcptWorkspaceMode.budget => tr.workspaceModeBudget,
};

/// Get the icon shown above [mode]'s label.
IconData _iconFor(OcptWorkspaceMode mode) => switch (mode) {
  OcptWorkspaceMode.screenplay => Icons.description_outlined,
  OcptWorkspaceMode.breakdown => Icons.fact_check_outlined,
  OcptWorkspaceMode.shotList => Icons.movie_filter_outlined,
  OcptWorkspaceMode.resources => Icons.groups_outlined,
  OcptWorkspaceMode.schedule => Icons.calendar_month_outlined,
  OcptWorkspaceMode.onSet => Icons.videocam_outlined,
  OcptWorkspaceMode.budget => Icons.payments_outlined,
};

/// One clickable entry of [OcptWorkspaceModeSwitcher].
class _OcptWorkspaceModeEntry extends StatelessWidget {
  /// The mode this entry represents.
  final OcptWorkspaceMode mode;

  /// Whether [mode] is the currently active one.
  final bool isActive;

  /// Whether the entry shows its label under the icon. When false the entry is icon-only and
  /// narrower, its label carried by the tooltip alone — the band's reduction on a narrow row.
  final bool showLabel;

  /// The width of the entry.
  final double width;

  /// How many conflicts wait for a decision in [mode], shown as a dot on its icon when above zero.
  final int openConflictCount;

  /// Called when this entry is tapped.
  final VoidCallback onTap;

  /// Class constructor
  const _OcptWorkspaceModeEntry({
    required this.mode,
    required this.isActive,
    required this.showLabel,
    required this.width,
    required this.openConflictCount,
    required this.onTap,
  });

  /// Build the workspace mode entry as a [SizedBox].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final color = isActive ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    final label = ocptWorkspaceModeLabel(tr, mode);
    final baseTooltip = mode.isImplemented ? label : tr.workspaceModeComingSoonTooltip(label);
    final tooltip = openConflictCount > 0
        ? '$baseTooltip · ${tr.conflictsModeDotTooltip(openConflictCount)}'
        : baseTooltip;

    return SizedBox(
      width: width,
      child: Tooltip(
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
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(color: color),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The icon of a mode switcher entry, carrying a small "coming soon" corner marker for a mode
/// that isn't implemented yet.
class _OcptWorkspaceModeIcon extends StatelessWidget {
  /// The mode this icon represents.
  final OcptWorkspaceMode mode;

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
    final icon = Icon(_iconFor(mode), size: 22, color: color);
    if (mode.isImplemented && !hasOpenConflicts) {
      return icon;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        if (!mode.isImplemented)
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
