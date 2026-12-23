// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_fountain_note_marker.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_note_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_popup.dart';

/// The drawing of the third page of the help of the screenplay mode: the entry the right click
/// offers to insert a note, and a line of the screenplay with the bubble of a note and its card.
class OcptEditorHelpNotesDrawing extends StatelessWidget {
  /// The size of the text the bubble sits in, in logical pixels.
  static const double _bubbleFontSize = 12;

  /// Class constructor
  const OcptEditorHelpNotesDrawing({super.key});

  /// Build the entry of the menu over the line and its card.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: OcptModeHelpPopup(
              maxWidth: 220,
              children: [
                PopupMenuItem<void>(
                  height: 32,
                  child: Row(
                    spacing: 8,
                    children: [
                      const Icon(Icons.sticky_note_2_outlined, size: 16),
                      Flexible(
                        child: Text(
                          tr.editorContextMenuInsertNoteAction,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Expanded(
                flex: 3,
                child: OcptEditorHelpSheet(
                  lines: [
                    OcptEditorHelpLine(
                      text: tr.editorHelpSampleDialogue,
                      isTrailingAtEnd: false,
                      trailing: OcptFountainNoteMarker(
                        fontSize: _bubbleFontSize,
                        semanticLabel: tr.editorNoteMarkerLabel,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: OcptNoteCard(text: tr.editorHelpSampleNote, isSelected: false),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
