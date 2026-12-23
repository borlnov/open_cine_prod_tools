// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// A menu as the drawings of the help of a mode show one: its entries (typically
/// [PopupMenuItem]s, the ones the toolbar menus are made of) on a plain surface with a thin
/// outline, as wide as its widest entry up to [maxWidth].
///
/// It draws a picture of an open menu and answers nothing; the dialog draws every drawing without
/// any gesture reaching it. It has no shadow, so that it reads the same on every surface.
class OcptModeHelpPopup extends StatelessWidget {
  /// The widest the menu may grow, in logical pixels.
  final double maxWidth;

  /// The entries of the menu.
  final List<Widget> children;

  /// Class constructor
  const OcptModeHelpPopup({super.key, this.maxWidth = 280, required this.children});

  /// Build the entries as a column on a rounded, outlined surface.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}
