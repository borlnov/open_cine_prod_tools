// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_drawer_side.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_sheet_detent.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_divider.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_drawer_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_phone_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';

/// Build the left dock / centre / right dock row, wiring the dividers to
/// [OcptWorkspaceShell.dockLayoutController] and reporting drag ends through
/// [OcptWorkspaceShell.onDockFractionsChanged].
///
/// Skips the [LayoutBuilder]/[ListenableBuilder]/dock-width machinery entirely when
/// [OcptWorkspaceShell.dockLayoutController] is null (a mode with no dock at all): `centre` then
/// simply fills the row.
///
/// Below [ocptCompactWidthBreakpoint] ([isCompact], resolved once by the caller from the very
/// same width the shell already reads for the toolbar) the two side docks can no longer coexist
/// with the centre floor as persistent columns, so the row reduces to
/// [_OcptWorkspaceCompactDrawers]: `centre` fills the whole width and at most one panel shows over
/// it, summoned by the toolbar's own dock toggles: an edge drawer, but for the right panel on a
/// phone, which is a sheet rising from the bottom (`OcptWorkspacePhoneSheet`). Above the breakpoint
/// the row keeps its persistent side columns unchanged.
class OcptWorkspaceDocksRow extends StatelessWidget {
  /// The shell whose panels and callbacks the row lays out.
  final OcptWorkspaceShell shell;

  /// Whether the window is below [ocptCompactWidthBreakpoint].
  final bool isCompact;

  /// Which compact drawer, if any, is open.
  final OcptWorkspaceDrawerSide compactDrawer;

  /// Called when the scrim closes the open compact drawer, or the sheet is closed.
  final VoidCallback onCompactDrawerClosed;

  /// Called when an entry is chosen in the left panel of a phone drawer.
  final VoidCallback onEntryPicked;

  /// The height the phone sheet of the right panel rests at.
  final OcptWorkspaceSheetDetent sheetDetent;

  /// Called with the height the phone sheet is to rest at.
  final ValueChanged<OcptWorkspaceSheetDetent> onSheetDetentChanged;

  /// The key keeping the right panel's state while it moves between the column, the drawer and the
  /// sheet.
  final GlobalKey rightPanelKey;

  /// Class constructor
  const OcptWorkspaceDocksRow({
    super.key,
    required this.shell,
    required this.isCompact,
    required this.compactDrawer,
    required this.onCompactDrawerClosed,
    required this.onEntryPicked,
    required this.sheetDetent,
    required this.onSheetDetentChanged,
    required this.rightPanelKey,
  });

  /// Build the workspace docks row as a [LayoutBuilder].
  @override
  Widget build(BuildContext context) {
    final controller = shell.dockLayoutController;
    if (controller == null) {
      return shell.centre;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final rowWidth = constraints.maxWidth;

        if (isCompact) {
          return _OcptWorkspaceCompactDrawers(
            shell: shell,
            compactDrawer: compactDrawer,
            rowWidth: rowWidth,
            onCompactDrawerClosed: onCompactDrawerClosed,
            onEntryPicked: onEntryPicked,
            sheetDetent: sheetDetent,
            onSheetDetentChanged: onSheetDetentChanged,
            rightPanelKey: rightPanelKey,
          );
        }

        return ListenableBuilder(
          listenable: controller,
          builder: (context, child) {
            final widths = OcptWorkspaceDock.resolveDockWidths(
              rowWidth: rowWidth,
              leftFraction: controller.leftFraction,
              rightFraction: controller.rightFraction,
              isLeftDockVisible: shell.leftPanel != null,
              isRightDockVisible: shell.rightPanel != null,
            );

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (shell.leftPanel != null) ...[
                  OcptWorkspaceDock(width: widths.left, child: shell.leftPanel!),
                  OcptWorkspaceDockDivider(
                    onDragUpdate: (deltaX) => controller.setLeftFraction(
                      OcptWorkspaceDock.clampLeftFraction(
                        controller.leftFraction + deltaX / rowWidth,
                        rowWidth,
                      ),
                    ),
                    onDragEnd: () => shell.onDockFractionsChanged?.call((
                      left: controller.leftFraction,
                      right: null,
                    )),
                  ),
                ],
                Expanded(child: shell.centre),
                if (shell.rightPanel != null) ...[
                  OcptWorkspaceDockDivider(
                    onDragUpdate: (deltaX) => controller.setRightFraction(
                      OcptWorkspaceDock.clampRightFraction(
                        controller.rightFraction - deltaX / rowWidth,
                        rowWidth,
                      ),
                    ),
                    onDragEnd: () => shell.onDockFractionsChanged?.call((
                      left: null,
                      right: controller.rightFraction,
                    )),
                  ),
                  OcptWorkspaceDock(
                    width: widths.right,
                    child: KeyedSubtree(key: rightPanelKey, child: shell.rightPanel!),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

/// Build the compact-width presentation of the docks row: [OcptWorkspaceShell.centre] fills the
/// whole row of [rowWidth], and at most one side panel — [compactDrawer]'s own choice — shows over
/// it.
///
/// The panels are summoned by the toolbar's own dock toggles (`OcptWorkspaceShellToolbar`), but
/// their visibility here is [compactDrawer] alone — never
/// [OcptWorkspaceShell.isLeftDockOpen]/[OcptWorkspaceShell.isRightDockOpen] — which is what keeps
/// both closed the moment a mode mounts and keeps the two mutually exclusive no matter what a
/// mode's own flags say. A side whose panel the mode never built
/// ([OcptWorkspaceShell.leftPanel]/[OcptWorkspaceShell.rightPanel] null) still has nothing at all
/// regardless of [compactDrawer], exactly as it has no column at an expanded width.
///
/// A panel is an edge drawer over the centre, behind a scrim that closes it when tapped, but for
/// the right panel on a phone ([ocptIsPhoneWidth]): there it is the sheet of
/// [OcptWorkspacePhoneSheet], with no scrim. That widget holds the centre at every compact width,
/// so the centre keeps its state when the window crosses the phone width.
///
/// A tablet-width drawer (a tablet in portrait, a narrow desktop window) opens to its dock's own
/// fraction of the row and carries the same [OcptWorkspaceDockDivider] a persistent column has on
/// its centre-facing edge, so it can be resized by touch just as a column is by mouse; the drag
/// reuses the very same [OcptWorkspaceShell.dockLayoutController] fraction, so a width set in
/// portrait carries over to the landscape columns and back. A phone-width left drawer fills the
/// whole row instead — there is no centre left to keep in view, so there is nothing to resize
/// against and no divider is drawn. The whole thing is wrapped in a [ListenableBuilder] on the
/// controller so a resize drag re-lays-out the drawer without rebuilding the centre underneath, the
/// same pattern the persistent columns use.
class _OcptWorkspaceCompactDrawers extends StatelessWidget {
  /// The shell whose panels and callbacks the row lays out.
  final OcptWorkspaceShell shell;

  /// Which compact drawer, if any, is open.
  final OcptWorkspaceDrawerSide compactDrawer;

  /// The width of the docks row.
  final double rowWidth;

  /// Called when the scrim closes the open drawer, or the sheet is closed.
  final VoidCallback onCompactDrawerClosed;

  /// Called when an entry is chosen in the left panel of a phone drawer.
  final VoidCallback onEntryPicked;

  /// The height the phone sheet of the right panel rests at.
  final OcptWorkspaceSheetDetent sheetDetent;

  /// Called with the height the phone sheet is to rest at.
  final ValueChanged<OcptWorkspaceSheetDetent> onSheetDetentChanged;

  /// The key keeping the right panel's state while it moves between the column, the drawer and the
  /// sheet.
  final GlobalKey rightPanelKey;

  /// Class constructor
  const _OcptWorkspaceCompactDrawers({
    required this.shell,
    required this.compactDrawer,
    required this.rowWidth,
    required this.onCompactDrawerClosed,
    required this.onEntryPicked,
    required this.sheetDetent,
    required this.onSheetDetentChanged,
    required this.rightPanelKey,
  });

  /// Build the workspace compact drawers as a [ListenableBuilder].
  @override
  Widget build(BuildContext context) {
    // Non-null in this branch: [OcptWorkspaceDocksRow] returns the bare centre when the controller
    // is null.
    final controller = shell.dockLayoutController!;
    final leftPanel = shell.leftPanel;
    final rightPanel = shell.rightPanel == null
        ? null
        : KeyedSubtree(key: rightPanelKey, child: shell.rightPanel!);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final colorScheme = Theme.of(context).colorScheme;
        final isLeftDrawerOpen = leftPanel != null && compactDrawer == OcptWorkspaceDrawerSide.left;
        final isRightDrawerOpen =
            rightPanel != null && compactDrawer == OcptWorkspaceDrawerSide.right;
        final isPhone = ocptIsPhoneWidth(rowWidth);
        final isDrawerOpen = isLeftDrawerOpen || (isRightDrawerOpen && !isPhone);

        return OcptWorkspacePhoneSheet(
          centre: shell.centre,
          panel: isPhone && isRightDrawerOpen ? rightPanel : null,
          detent: sheetDetent,
          onDetentChanged: onSheetDetentChanged,
          onClosed: onCompactDrawerClosed,
          overlays: [
            if (isDrawerOpen)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onCompactDrawerClosed,
                  child: ColoredBox(color: colorScheme.scrim.withValues(alpha: 0.46)),
                ),
              ),
            if (isLeftDrawerOpen)
              _OcptWorkspaceCompactDrawer(
                controller: controller,
                rowWidth: rowWidth,
                isLeft: true,
                panel: isPhone
                    ? OcptWorkspaceDrawerScope(onEntryPicked: onEntryPicked, child: leftPanel)
                    : leftPanel,
                onDockFractionsChanged: shell.onDockFractionsChanged,
              ),
            if (isRightDrawerOpen && !isPhone)
              _OcptWorkspaceCompactDrawer(
                controller: controller,
                rowWidth: rowWidth,
                isLeft: false,
                panel: rightPanel,
                onDockFractionsChanged: shell.onDockFractionsChanged,
              ),
          ],
        );
      },
    );
  }
}

/// Build one open compact drawer, anchored to [isLeft]'s edge of the row of [rowWidth].
///
/// On a phone ([ocptIsPhoneWidth]), where only the left side has a drawer, it fills the whole row
/// and is not resizable. On a wider
/// compact row it opens to [controller]'s clamped fraction and carries an
/// [OcptWorkspaceDockDivider] on its centre-facing edge, wired exactly like the matching
/// persistent column's — the left drawer's handle on its right, the right drawer's on its left —
/// so the drag sign and the persistence through [OcptWorkspaceShell.onDockFractionsChanged] are
/// identical.
class _OcptWorkspaceCompactDrawer extends StatelessWidget {
  /// The controller holding the dock fractions.
  final OcptWorkspaceDockLayoutController controller;

  /// The width of the docks row.
  final double rowWidth;

  /// Whether the drawer is anchored to the left edge.
  final bool isLeft;

  /// The panel the drawer shows.
  final Widget panel;

  /// Called with the fractions a resize drag ended on.
  final ValueChanged<({double? left, double? right})>? onDockFractionsChanged;

  /// Class constructor
  const _OcptWorkspaceCompactDrawer({
    required this.controller,
    required this.rowWidth,
    required this.isLeft,
    required this.panel,
    required this.onDockFractionsChanged,
  });

  /// Build the workspace compact drawer as a [Positioned].
  @override
  Widget build(BuildContext context) {
    if (ocptIsPhoneWidth(rowWidth)) {
      return Positioned.fill(
        child: OcptWorkspaceDock(width: rowWidth, child: panel),
      );
    }

    final fraction = isLeft
        ? OcptWorkspaceDock.clampLeftFraction(controller.leftFraction, rowWidth)
        : OcptWorkspaceDock.clampRightFraction(controller.rightFraction, rowWidth);
    final drawerWidth = fraction * rowWidth;

    final divider = OcptWorkspaceDockDivider(
      onDragUpdate: (deltaX) => isLeft
          ? controller.setLeftFraction(
              OcptWorkspaceDock.clampLeftFraction(
                controller.leftFraction + deltaX / rowWidth,
                rowWidth,
              ),
            )
          : controller.setRightFraction(
              OcptWorkspaceDock.clampRightFraction(
                controller.rightFraction - deltaX / rowWidth,
                rowWidth,
              ),
            ),
      onDragEnd: () => onDockFractionsChanged?.call(
        isLeft
            ? (left: controller.leftFraction, right: null)
            : (left: null, right: controller.rightFraction),
      ),
    );
    final dock = OcptWorkspaceDock(width: drawerWidth, child: panel);

    return Positioned(
      top: 0,
      bottom: 0,
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      width: drawerWidth + OcptWorkspaceDock.dividerHitWidth,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: isLeft ? [dock, divider] : [divider, dock],
      ),
    );
  }
}
