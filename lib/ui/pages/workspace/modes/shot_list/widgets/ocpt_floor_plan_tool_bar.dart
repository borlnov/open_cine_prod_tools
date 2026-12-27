// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_tool.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_viewport_controller.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_import_progress.dart';

/// The floor plans view's own tool bar, across the top of the canvas.
///
/// Offers [OcptFloorPlanTool.select], [OcptFloorPlanTool.setElement], the shot-scoped foursome
/// ([OcptFloorPlanTool.camera]/[OcptFloorPlanTool.character]/[OcptFloorPlanTool.light]/
/// [OcptFloorPlanTool.arrow]) and [OcptFloorPlanTool.label], plus the underlay import action, never
/// a toggled tool since picking a file is a one-shot action.
///
/// **No tool is ever dimmed**: every shot-scoped tool always has the current shot to place onto,
/// so the only reason a button is withheld
/// (a null `onPressed`, never a visually-identical disabled look grafted on top) is [isReadOnly].
/// The zoom cluster on the trailing edge reads/writes [viewportController] directly (a discrete
/// click is already a "settled" zoom, unlike the canvas's own scroll-wheel zoom — see that
/// controller's own doc comment) and stays available under [isReadOnly], since zoom only reads.
/// The trailing `Recenter` button ([onRecenterRequested]) fits the viewport back onto the plan's
/// own content on demand — the same fit the view applies automatically when a set opens or a
/// set tab switches (`OcptFloorPlanView`'s own doc comment).
class OcptFloorPlanToolBar extends StatelessWidget {
  /// The currently active tool.
  final OcptFloorPlanTool activeTool;

  /// The live zoom/pan controller the zoom cluster reads and writes.
  final OcptFloorPlanViewportController viewportController;

  /// Whether the mode shows a project version being previewed read-only.
  final bool isReadOnly;

  /// Whether the selected set already carries an underlay — swaps the action's own label between
  /// `Import underlay` and `Replace underlay`.
  final bool hasUnderlay;

  /// Called with the tool just picked.
  final ValueChanged<OcptFloorPlanTool> onToolSelected;

  /// Called when the underlay action is clicked, or null while withheld.
  final VoidCallback? onUnderlayImportRequested;

  /// Whether a picture is being imported as the underlay, the action showing it and doing nothing
  /// meanwhile.
  final bool isUnderlayImporting;

  /// Called with the zoom just settled on by a tool bar button.
  final ValueChanged<double> onZoomSettled;

  /// Called when the `Recenter` button is clicked — fits the viewport back onto the plan's own
  /// content, on demand. A view action, never withheld:
  /// it only reads, and stays available under [isReadOnly] the same way the zoom cluster does.
  final VoidCallback onRecenterRequested;

  /// Class constructor
  const OcptFloorPlanToolBar({
    super.key,
    required this.activeTool,
    required this.viewportController,
    required this.isReadOnly,
    required this.hasUnderlay,
    required this.onToolSelected,
    required this.onUnderlayImportRequested,
    this.isUnderlayImporting = false,
    required this.onZoomSettled,
    required this.onRecenterRequested,
  });

  /// Build the floor plan tool bar as a [Padding].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    // A wide bar (every tool cluster, the underlay action): the leading cluster scrolls
    // horizontally on its own on a narrower window, while the underlay action and the zoom
    // cluster — the two controls worth always keeping in reach — stay pinned at the trailing edge.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ToolButton(
                    activeTool: activeTool,
                    isReadOnly: isReadOnly,
                    onToolSelected: onToolSelected,
                    tool: OcptFloorPlanTool.select,
                    icon: Icons.near_me_outlined,
                    tooltip: tr.shotListFloorPlanToolSelectAction,
                  ),
                  const SizedBox(width: 4),
                  _ToolButton(
                    activeTool: activeTool,
                    isReadOnly: isReadOnly,
                    onToolSelected: onToolSelected,
                    tool: OcptFloorPlanTool.setElement,
                    icon: Icons.chair_outlined,
                    tooltip: tr.shotListFloorPlanToolSetElementAction,
                  ),
                  const SizedBox(width: 12),
                  VerticalDivider(width: 1, color: theme.colorScheme.outlineVariant),
                  const SizedBox(width: 12),
                  _ToolButton(
                    activeTool: activeTool,
                    isReadOnly: isReadOnly,
                    onToolSelected: onToolSelected,
                    tool: OcptFloorPlanTool.camera,
                    icon: Icons.videocam_outlined,
                    tooltip: tr.shotListFloorPlanToolCameraAction,
                  ),
                  const SizedBox(width: 4),
                  _ToolButton(
                    activeTool: activeTool,
                    isReadOnly: isReadOnly,
                    onToolSelected: onToolSelected,
                    tool: OcptFloorPlanTool.character,
                    icon: Icons.person_outline,
                    tooltip: tr.shotListFloorPlanToolCharacterAction,
                  ),
                  const SizedBox(width: 4),
                  _ToolButton(
                    activeTool: activeTool,
                    isReadOnly: isReadOnly,
                    onToolSelected: onToolSelected,
                    tool: OcptFloorPlanTool.light,
                    icon: Icons.wb_incandescent_outlined,
                    tooltip: tr.shotListFloorPlanToolLightAction,
                  ),
                  const SizedBox(width: 4),
                  _ToolButton(
                    activeTool: activeTool,
                    isReadOnly: isReadOnly,
                    onToolSelected: onToolSelected,
                    tool: OcptFloorPlanTool.arrow,
                    icon: Icons.north_east_outlined,
                    tooltip: tr.shotListFloorPlanToolArrowAction,
                  ),
                  const SizedBox(width: 12),
                  VerticalDivider(width: 1, color: theme.colorScheme.outlineVariant),
                  const SizedBox(width: 12),
                  _ToolButton(
                    activeTool: activeTool,
                    isReadOnly: isReadOnly,
                    onToolSelected: onToolSelected,
                    tool: OcptFloorPlanTool.label,
                    icon: Icons.label_outline,
                    tooltip: tr.shotListFloorPlanToolLabelAction,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: isUnderlayImporting ? null : onUnderlayImportRequested,
            icon: isUnderlayImporting
                ? const OcptImportProgress()
                : const Icon(Icons.image_outlined, size: 16),
            label: Text(
              hasUnderlay
                  ? tr.shotListFloorPlanReplaceUnderlayAction
                  : tr.shotListFloorPlanImportUnderlayAction,
            ),
          ),
          const SizedBox(width: 12),
          _ZoomCluster(
            viewportController: viewportController,
            onZoomSettled: onZoomSettled,
            onRecenterRequested: onRecenterRequested,
          ),
        ],
      ),
    );
  }
}

/// One tool bar toggle button. Never dimmed: the only way it is withheld is [isReadOnly] on every
/// tool but `select`, which only ever reads.
class _ToolButton extends StatelessWidget {
  /// The tool this button arms.
  final OcptFloorPlanTool tool;

  /// The tool currently armed.
  final OcptFloorPlanTool activeTool;

  /// The button's icon.
  final IconData icon;

  /// The button's tooltip.
  final String tooltip;

  /// Whether a read-only preview withholds every tool but `select`.
  final bool isReadOnly;

  /// Called with [tool] when the button is clicked.
  final ValueChanged<OcptFloorPlanTool> onToolSelected;

  /// Class constructor
  const _ToolButton({
    required this.tool,
    required this.activeTool,
    required this.icon,
    required this.tooltip,
    required this.isReadOnly,
    required this.onToolSelected,
  });

  /// Build the tool button as a [Tooltip].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isActive = tool == activeTool;
    // `select` only ever reads (it picks/moves nothing by itself); every other tool writes the
    // moment it is used, so it is withheld under a read-only preview along with everything else
    // that writes (deliverable 9): a null `onPressed`, not a visually-identical no-op handler.
    final isWithheld = isReadOnly && tool != OcptFloorPlanTool.select;

    return Tooltip(
      message: tooltip,
      child: IconButton.filled(
        onPressed: isWithheld ? null : () => onToolSelected(tool),
        icon: Icon(icon, size: 18),
        style: IconButton.styleFrom(
          backgroundColor: isActive
              ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
              : Colors.transparent,
          foregroundColor: isActive
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
          minimumSize: const Size(
            ocpt_theme.ocptToolbarChromeButtonSize,
            ocpt_theme.ocptToolbarChromeButtonSize,
          ),
        ),
      ),
    );
  }
}

/// The trailing zoom out / percentage / zoom in cluster, always available (a read).
class _ZoomCluster extends StatelessWidget {
  /// The viewport whose zoom the cluster reads and sets.
  final OcptFloorPlanViewportController viewportController;

  /// Called with the settled zoom once a button changed it.
  final ValueChanged<double> onZoomSettled;

  /// Called when the recenter button is clicked.
  final VoidCallback onRecenterRequested;

  /// Class constructor
  const _ZoomCluster({
    required this.viewportController,
    required this.onZoomSettled,
    required this.onRecenterRequested,
  });

  /// Build the zoom cluster as a [ListenableBuilder].
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: viewportController,
    builder: (context, _) {
      final zoom = viewportController.zoom;

      // A compact `IconButton` (own constraints/padding, no Material default tap target padding
      // out to 48px) throughout this cluster: four buttons plus the percentage readout already
      // sit at the edge of a narrow window's own available width (`ocptToolbarChromeButtonSize`
      // mirrors this for the leading tool buttons).
      const buttonConstraints = BoxConstraints(minWidth: 28, minHeight: 28);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: Tr.of(context).shotListFloorPlanZoomOutAction,
            child: IconButton(
              onPressed: () => _applyZoom(zoom / 1.25),
              icon: const Icon(Icons.remove, size: 16),
              padding: EdgeInsets.zero,
              constraints: buttonConstraints,
              visualDensity: VisualDensity.compact,
            ),
          ),
          SizedBox(width: 40, child: Center(child: Text("${(zoom * 100).round()}%"))),
          Tooltip(
            message: Tr.of(context).shotListFloorPlanZoomInAction,
            child: IconButton(
              onPressed: () => _applyZoom(zoom * 1.25),
              icon: const Icon(Icons.add, size: 16),
              padding: EdgeInsets.zero,
              constraints: buttonConstraints,
              visualDensity: VisualDensity.compact,
            ),
          ),
          Tooltip(
            message: Tr.of(context).shotListFloorPlanZoomResetAction,
            child: IconButton(
              onPressed: () => _applyZoom(1),
              icon: const Icon(Icons.center_focus_strong_outlined, size: 16),
              padding: EdgeInsets.zero,
              constraints: buttonConstraints,
              visualDensity: VisualDensity.compact,
            ),
          ),
          Tooltip(
            message: Tr.of(context).shotListFloorPlanRecenterAction,
            child: IconButton(
              onPressed: onRecenterRequested,
              icon: const Icon(Icons.fit_screen_outlined, size: 16),
              padding: EdgeInsets.zero,
              constraints: buttonConstraints,
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      );
    },
  );

  /// Set [viewportController]'s own zoom immediately (a click is already a settled gesture, no
  /// debounce needed unlike the canvas's own scroll wheel), then report it.
  void _applyZoom(double value) {
    viewportController.setZoom(value);
    onZoomSettled(viewportController.zoom);
  }
}
