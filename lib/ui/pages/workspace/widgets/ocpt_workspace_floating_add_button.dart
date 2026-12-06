// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// Overlay [child] — a production mode's own centre content — with a floating "add" affordance,
/// drawn only at a compact width.
///
/// Below `ocptCompactWidthBreakpoint` the workspace shell's side docks reduce to edge drawers
/// (`OcptWorkspaceShell`), so a record can no longer be added from a persistent dock: the shot list
/// mode's `+ Shot` sits in the left dock, and the budget mode's `+ New` sits in the header band
/// that stays reachable, but neither is worth summoning a drawer for on a phone or a tablet. This
/// widget gives the centre its own way in, wired to the very same creation flow the desktop control
/// already fires — never a new one — so the two stay in lockstep by construction.
///
/// [isVisible] is the caller's own `ocptIsCompactWidth` reading of the workspace's width, taken
/// *outside* this widget (over the shell's own row width, not [child]'s own — narrowed by whichever
/// docks are open at an expanded width, which would misdetect compactness): a mode measures it
/// once, alongside every other width-keyed decision the shell's own [LayoutBuilder] makes.
///
/// [onPressed] is withheld — a null callback, never a disabled button — exactly when the desktop
/// affordance it mirrors would be: under a read-only version preview, or whenever nothing can be
/// added right now. A null [onPressed] draws no button at all, matching the app's standing
/// read-only idiom (`CLAUDE.md`).
class OcptWorkspaceFloatingAddButton extends StatelessWidget {
  /// The mode's own centre content, drawn unchanged under the floating button.
  final Widget child;

  /// Whether the workspace is at a compact width — see the class doc comment for how the caller
  /// reads it.
  final bool isVisible;

  /// The label the button carries — the same word its desktop sibling already uses (`+ Shot`,
  /// `New`), resolved by the mode so no manager ever sees a `Tr`.
  final String label;

  /// A leading icon to draw before [label], or null when the label already carries its own visual
  /// cue (the shot list's `+ Shot` reads as a plus sign on its own).
  ///
  /// Required — non-null — when [iconOnly] is true, since it is then the button's only visible
  /// content.
  final IconData? icon;

  /// Fires the mode's existing record-creation flow, or null to withhold the button entirely.
  final VoidCallback? onPressed;

  /// Draws a plain, icon-only [FloatingActionButton] instead of the default labelled
  /// [FloatingActionButton.extended].
  ///
  /// [label] is not dropped in this mode — it becomes the button's [Tooltip]/semantic label, so the
  /// affordance still reads for accessibility even though no text is drawn. Use this when the
  /// mode's own header band already carries the labelled control at a wide width and the floating
  /// button only needs to stand in for it at a compact one, where the shorter affordance reads more
  /// like a mobile "add" action (the budget mode's `+ New` does this; the shot list's `+ Shot` does
  /// not, and keeps the default extended button). Requires [icon] to be non-null.
  final bool iconOnly;

  /// The entries of a menu the button opens instead of firing [onPressed], or null when it fires
  /// [onPressed] directly. The shot list's `+ Shot` offers `Shot` and `Sound only` this way.
  ///
  /// [onPressed] still decides whether the button shows at all: while it is null nothing is drawn,
  /// menu or not.
  final List<Widget>? menuChildren;

  /// Class constructor
  const OcptWorkspaceFloatingAddButton({
    super.key,
    required this.child,
    required this.isVisible,
    required this.label,
    this.icon,
    required this.onPressed,
    this.iconOnly = false,
    this.menuChildren,
  }) : assert(
         !iconOnly || icon != null,
         "iconOnly requires a non-null icon: it is the button's only visible content.",
       );

  /// Build the workspace floating add button as a [Stack].
  @override
  Widget build(BuildContext context) {
    final onPressed = this.onPressed;
    if (!isVisible || onPressed == null) {
      return child;
    }

    final menuChildren = this.menuChildren;

    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          right: 16,
          bottom: 16,
          child: menuChildren == null
              ? _OcptFloatingAddAction(
                  label: label,
                  icon: icon,
                  iconOnly: iconOnly,
                  onPressed: onPressed,
                )
              : MenuAnchor(
                  menuChildren: menuChildren,
                  builder: (context, controller, _) => _OcptFloatingAddAction(
                    label: label,
                    icon: icon,
                    iconOnly: iconOnly,
                    onPressed: () => controller.isOpen ? controller.close() : controller.open(),
                  ),
                ),
        ),
      ],
    );
  }
}

/// The floating button itself: a plain icon-only one, or an extended one carrying [label] and,
/// when given, [icon].
class _OcptFloatingAddAction extends StatelessWidget {
  /// The label of the extended button, or its tooltip while [iconOnly].
  final String label;

  /// The leading icon, the only content of an [iconOnly] button.
  final IconData? icon;

  /// Whether to draw a plain, icon-only button.
  final bool iconOnly;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptFloatingAddAction({
    required this.label,
    required this.icon,
    required this.iconOnly,
    required this.onPressed,
  });

  /// Build the button.
  @override
  Widget build(BuildContext context) {
    final icon = this.icon;

    return iconOnly
        ? FloatingActionButton(onPressed: onPressed, tooltip: label, child: Icon(icon))
        : icon == null
        ? FloatingActionButton.extended(onPressed: onPressed, label: Text(label))
        : FloatingActionButton.extended(onPressed: onPressed, icon: Icon(icon), label: Text(label));
  }
}
