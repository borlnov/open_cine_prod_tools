// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_more_modes_sheet.dart';

/// The width of one mode entry with its label, narrow enough for every mode to be named from the
/// width of a portrait tablet.
const _entryWidth = 96.0;

/// The widest one mode entry gets once the band drops its labels for icons alone, wide enough for
/// the tapped icon and its active wash without crowding its neighbours.
const _iconOnlyEntryWidth = 56.0;

/// The persistent bottom band choosing which production mode fills the rest of the window.
///
/// Every mode is selectable (decision: a disabled bar reads as a bug). The "coming soon" corner
/// marker of [OcptWorkspaceModeEntry] is dormant rather than removed:
/// [OcptWorkspaceMode.isImplemented] stays an explicit, extensible check rather than a bare `true`
/// for exactly this reason, so a mode added ahead of its own content finds the marker already wired
/// rather than having to reinvent it.
///
/// On a phone (`ocptIsPhoneWidth`) the band holds the first [ocptPhoneBarModeCount] modes of
/// [phoneModeOrder] and `More`, sharing the width. `More` opens the other modes, and takes the icon
/// and the name of the active mode when that one is among them.
///
/// Wider, it holds every mode in the enum's order, dropping its labels for icons alone once the row
/// is too narrow for the labelled band (`OcptWorkspaceMode.values.length * _entryWidth`). These are
/// pure width reductions, so the widget reads no platform.
class OcptWorkspaceModeSwitcher extends StatelessWidget {
  /// The currently active mode.
  final OcptWorkspaceMode activeMode;

  /// Called with the mode the user picked.
  final ValueChanged<OcptWorkspaceMode> onModeSelected;

  /// The order of the modes on a phone, naming every mode once.
  final List<OcptWorkspaceMode> phoneModeOrder;

  /// Called when the user asks to choose [phoneModeOrder].
  final VoidCallback onPhoneModeOrderRequested;

  /// How many conflicts wait for a decision in each mode: a mode with at least one gets a dot.
  final Map<OcptWorkspaceMode, int> openConflictCounts;

  /// Class constructor
  const OcptWorkspaceModeSwitcher({
    super.key,
    required this.activeMode,
    required this.onModeSelected,
    required this.phoneModeOrder,
    required this.onPhoneModeOrderRequested,
    this.openConflictCounts = const {},
  });

  /// Build the workspace mode switcher as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      height: ocpt_theme.ocptModeSwitcherHeight,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (ocptIsPhoneWidth(constraints.maxWidth)) {
            final barModes = phoneModeOrder.take(ocptPhoneBarModeCount).toList(growable: false);
            final otherModes = phoneModeOrder.skip(ocptPhoneBarModeCount).toList(growable: false);
            final isActiveHidden = otherModes.contains(activeMode);

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final mode in barModes)
                  Expanded(
                    child: OcptWorkspaceModeEntry(
                      mode: mode,
                      isActive: mode == activeMode,
                      openConflictCount: openConflictCounts[mode] ?? 0,
                      onTap: () => onModeSelected(mode),
                    ),
                  ),
                Expanded(
                  child: OcptWorkspaceModeEntry(
                    mode: isActiveHidden ? activeMode : null,
                    isActive: isActiveHidden,
                    opensOtherModes: true,
                    openConflictCount: otherModes.fold(
                      0,
                      (count, mode) => count + (openConflictCounts[mode] ?? 0),
                    ),
                    onTap: () => unawaited(_openOtherModes(context, otherModes)),
                  ),
                ),
              ],
            );
          }

          final showLabel = constraints.maxWidth >= OcptWorkspaceMode.values.length * _entryWidth;
          final entryWidth = showLabel
              ? _entryWidth
              : math.min(
                  _iconOnlyEntryWidth,
                  constraints.maxWidth / OcptWorkspaceMode.values.length,
                );

          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final mode in OcptWorkspaceMode.values)
                SizedBox(
                  width: entryWidth,
                  child: OcptWorkspaceModeEntry(
                    mode: mode,
                    isActive: mode == activeMode,
                    showLabel: showLabel,
                    openConflictCount: openConflictCounts[mode] ?? 0,
                    onTap: () => onModeSelected(mode),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Show [otherModes], then report what was chosen among them.
  Future<void> _openOtherModes(BuildContext context, List<OcptWorkspaceMode> otherModes) async {
    final answer = await OcptWorkspaceMoreModesSheet.show(
      context,
      modes: otherModes,
      activeMode: activeMode,
      openConflictCounts: openConflictCounts,
    );
    switch (answer) {
      case OcptMoreModesPicked(:final mode):
        onModeSelected(mode);
      case OcptMoreModesOrderRequested():
        onPhoneModeOrderRequested();
      case null:
        break;
    }
  }
}
