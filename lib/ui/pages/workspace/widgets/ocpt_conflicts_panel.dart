// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_resolved_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch_segment.dart';

/// The `Conflicts` tab every mode's right dock hosts: the open conflicts of the mode (or of every
/// mode, through the scope toggle), each as a card with its actions, and the conflicts decided in
/// the last thirty days in a collapsed section underneath.
///
/// The one panel and the one bloc (`OcptConflictsBloc`) are shared by the six modes; [mode] says
/// which one hosts it, [onGoToRequested] is that mode's way of scrolling to a conflict of its own,
/// and a conflict of another mode is reached by switching to it.
class OcptConflictsPanel extends StatelessWidget {
  /// The mode whose dock hosts this panel.
  final OcptWorkspaceMode mode;

  /// Called with a card of [mode] to bring its object into view, or null when the mode has no
  /// such way.
  final ValueChanged<OcptConflictGroup>? onGoToRequested;

  /// Class constructor
  const OcptConflictsPanel({super.key, required this.mode, this.onGoToRequested});

  /// Build the conflicts panel.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final tr = Tr.of(context);
      final theme = Theme.of(context);
      bool isShown(OcptConflictGroup group) => state.isAllModes || group.mode == mode;
      final open = state.openGroups.where(isShown).toList();
      final resolved = state.resolvedGroups.where(isShown).toList();

      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: OcptViewSwitch<bool>(
              segments: [
                OcptViewSwitchSegment(
                  value: false,
                  label: tr.conflictsScopeThisMode(state.openCountOf(mode)),
                ),
                OcptViewSwitchSegment(
                  value: true,
                  label: tr.conflictsScopeAllModes(state.openCount),
                ),
              ],
              value: state.isAllModes,
              onChanged: (isAllModes) => ocptAddConflictsEvent(
                context,
                OcptConflictsScopeSelectedEvent(isAllModes: isAllModes),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (open.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                tr.conflictsEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final group in open) ...[
            OcptConflictWiredCard(
              group: group,
              state: state,
              onGoToRequested: _goToFor(context, group),
            ),
            const SizedBox(height: 8),
          ],
          if (resolved.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                tr.conflictResolvedSection(resolved.length),
                style: theme.textTheme.labelMedium,
              ),
              children: [
                for (final group in resolved) ...[
                  OcptConflictResolvedCard(
                    group: group,
                    deviceLabel: (deviceId) => ocptConflictDeviceLabel(tr, state, deviceId),
                    locationLabel: ocptConflictLocationLabel(tr, group),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
        ],
      );
    },
  );

  /// Get what the "go to the passage" action of [group] does, or null when it has none: the mode's
  /// own handler for a conflict of this mode in the episode on screen, a switch to the mode and the
  /// episode that own it otherwise, which lands on the passage once it is loaded.
  VoidCallback? _goToFor(BuildContext context, OcptConflictGroup group) {
    final groupMode = group.mode;
    if (groupMode == null) {
      return null;
    }

    final selectedEpisodeId = ocptSelectedEpisodeId(context);
    final isOtherEpisode =
        selectedEpisodeId != null &&
        group.screenplayId.isNotEmpty &&
        group.screenplayId != selectedEpisodeId;
    if (groupMode == mode && !isOtherEpisode) {
      final handler = onGoToRequested;

      return handler == null ? null : () => handler(group);
    }

    return () => ocptRequestMode(
      context,
      groupMode,
      episodeId: isOtherEpisode ? group.screenplayId : null,
      revealRequest: groupMode == OcptWorkspaceMode.screenplay
          ? OcptScreenplayRevealRequest(conflictId: group.id)
          : null,
    );
  }
}
