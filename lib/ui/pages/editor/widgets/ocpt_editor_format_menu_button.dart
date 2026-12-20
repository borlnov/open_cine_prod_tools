// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The `Format` button of the compact toolbar, the one that opens the menu holding the block type
/// and the inline styles (`OcptEditorFormatOverflowMenu`), drawn on its own so that the help of the
/// mode shows the very button the toolbar has.
class OcptEditorFormatMenuButton extends StatelessWidget {
  /// Called when the button is pressed.
  final VoidCallback? onPressed;

  /// Class constructor
  const OcptEditorFormatMenuButton({super.key, this.onPressed});

  /// Build the button as an [IconButton].
  @override
  Widget build(BuildContext context) => IconButton(
    // The canonical "format text" glyph (an A with a baseline bar) — reads as text styling,
    // and no longer collides with the mode overflow's own `⋮`.
    icon: const Icon(Icons.text_format, size: 22),
    tooltip: Tr.of(context).editorFormatMenuTooltip,
    onPressed: onPressed,
  );
}
