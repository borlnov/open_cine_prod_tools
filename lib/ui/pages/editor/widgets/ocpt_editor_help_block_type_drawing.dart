// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_block_type_dropdown.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_format_menu_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_popup.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_fountain_line_type_labels.dart';

/// The drawing of the second page of the help of the screenplay mode: the control of the toolbar
/// that names the type of the line (the dropdown on a wide window, the `Format` button on a compact
/// one) and the choice of types it opens, the current one checked.
class OcptEditorHelpBlockTypeDrawing extends StatelessWidget {
  /// The types listed in the choice, the first of which is not the current one.
  static const List<FountainLineType> _listedTypes = [
    FountainLineType.sceneHeading,
    FountainLineType.action,
    FountainLineType.character,
    FountainLineType.dialogue,
  ];

  /// The type the line being written has, the one checked.
  static const FountainLineType _currentType = FountainLineType.character;

  /// Whether the toolbar carries the block type dropdown (a wide window) rather than the `Format`
  /// button (a compact one).
  final bool isWide;

  /// Class constructor
  const OcptEditorHelpBlockTypeDrawing({super.key, required this.isWide});

  /// Build the control of the toolbar beside the choice it opens.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (isWide) ...[
            OcptEditorBlockTypeDropdown(currentType: _currentType, onTypeSelected: (_) {}),
            const Icon(Icons.format_bold, size: 20),
            const Icon(Icons.format_italic, size: 20),
            const Icon(Icons.format_underlined, size: 20),
          ] else
            const OcptEditorFormatMenuButton(),
          Flexible(
            child: OcptModeHelpPopup(
              maxWidth: 200,
              children: [
                for (final type in _listedTypes)
                  PopupMenuItem<void>(
                    height: 32,
                    child: Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            ocptFountainLineTypeLabel(tr, type),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (type == _currentType) const Icon(Icons.check, size: 16),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
