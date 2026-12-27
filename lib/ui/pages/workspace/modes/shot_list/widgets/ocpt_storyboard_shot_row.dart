// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_aspect_ratio.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_tool.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_panel_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_shot_leader_card.dart';

/// One shot of the board: `OcptStoryboardShotLeaderCard` on the left, `OcptStoryboardPanelStrip` on
/// the right. The row *is* the shot — clicking anywhere in the leader card selects it, matching the
/// table's own row-selects-the-shot rule.
class OcptStoryboardShotRow extends StatelessWidget {
  /// The shot this row shows.
  final OcptShot shot;

  /// [shot]'s own attached roles, for the leader card.
  final List<OcptRole> attachedRoles;

  /// [shot]'s own panels, in order.
  final List<OcptStoryboardPanel> panels;

  /// The common panel height every frame of this row's strip is drawn at.
  final OcptStoryboardPanelSize panelSize;

  /// Whether this is the currently selected shot.
  final bool isSelected;

  /// The id of the currently selected panel, or null.
  final String? selectedPanelId;

  /// Whether the mode shows a project version being previewed read-only.
  final bool isReadOnly;

  /// Called when the leader card is clicked, selecting this shot.
  final VoidCallback onTap;

  /// Called with a panel's id when one of this row's frames is clicked.
  final ValueChanged<String> onPanelSelected;

  /// Called when this row's own `Import frame` slot is clicked, or null while withheld.
  final VoidCallback? onImportRequested;

  /// Whether a picture is being imported into this shot.
  final bool isImporting;

  /// The ids of the panels whose picture is being replaced.
  final Set<String> replacingPanelIds;

  /// Called with a panel's id when its own `Replace image` action is clicked, or null while
  /// withheld.
  final ValueChanged<String>? onReplaceRequested;

  /// Called with a panel's id when its own `Delete panel` action is clicked — only asks, see
  /// `OcptStoryboardPanelFrame`'s own doc comment — or null while withheld.
  final ValueChanged<String>? onDeleteRequested;

  /// Called with a panel's id and its new 0-based position when a frame of this row is dragged to
  /// reorder, or null while withheld.
  final void Function(String panelId, int newPosition)? onPanelReordered;

  /// The annotation tool currently on for this row's own strip, or null while none is — the board
  /// has already narrowed this down to the selected shot only, see `OcptStoryboardBoard`'s own
  /// doc comment.
  final OcptStoryboardAnnotationTool? activeAnnotationTool;

  /// The id of the currently selected mark, or null while none is.
  final String? selectedAnnotationId;

  /// Called with a panel's id, the new mark's kind and its normalised tail/head once a drag draws
  /// an arrow, or null while withheld.
  final void Function(
    String panelId,
    OcptStoryboardAnnotationKind kind,
    double x1,
    double y1,
    double x2,
    double y2,
  )?
  onAnnotationDrawn;

  /// Called with a panel's id and a normalised point once a click places a label there, or null
  /// while withheld.
  final void Function(String panelId, double x, double y)? onLabelPlaced;

  /// Called with a mark's id when it is clicked, selecting it. Never withheld.
  final ValueChanged<String>? onAnnotationSelected;

  /// Class constructor
  const OcptStoryboardShotRow({
    super.key,
    required this.shot,
    required this.attachedRoles,
    required this.panels,
    required this.panelSize,
    required this.isSelected,
    required this.selectedPanelId,
    required this.isReadOnly,
    required this.onTap,
    required this.onPanelSelected,
    required this.onImportRequested,
    required this.onReplaceRequested,
    required this.onDeleteRequested,
    required this.onPanelReordered,
    this.isImporting = false,
    this.replacingPanelIds = const {},
    required this.activeAnnotationTool,
    required this.selectedAnnotationId,
    required this.onAnnotationDrawn,
    required this.onLabelPlaced,
    required this.onAnnotationSelected,
  });

  /// Build the storyboard shot row as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
            : Colors.transparent,
        border: Border(
          left: BorderSide(
            color: isSelected ? theme.colorScheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onTap,
            mouseCursor: ocpt_theme.ocptClickableCursor,
            borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
            child: OcptStoryboardShotLeaderCard(shot: shot, attachedRoles: attachedRoles),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OcptStoryboardPanelStrip(
              panels: panels,
              aspectRatio: ocptAspectRatioOf(shot.recordingFormat),
              height: panelSize.height,
              selectedPanelId: selectedPanelId,
              isReadOnly: isReadOnly,
              onPanelSelected: onPanelSelected,
              onReplaceRequested: onReplaceRequested,
              onDeleteRequested: onDeleteRequested,
              onImportRequested: onImportRequested,
              isImporting: isImporting,
              replacingPanelIds: replacingPanelIds,
              onReordered: onPanelReordered,
              activeAnnotationTool: activeAnnotationTool,
              selectedAnnotationId: selectedAnnotationId,
              onAnnotationDrawn: onAnnotationDrawn,
              onLabelPlaced: onLabelPlaced,
              onAnnotationSelected: onAnnotationSelected,
            ),
          ),
        ],
      ),
    );
  }
}
