// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_block_type_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_find_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_notes_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_help_typing_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_framed.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';

/// Tell whether the help of the screenplay mode may open by itself: not under a read-only preview
/// ([isReadOnly]), where the toolbar does not carry what the pages talk about, and not while the
/// raw Fountain text is the live surface ([isRawMode]), whose toolbar has no block type control,
/// no Format menu and no right-click menu, which the pages describe. An empty screenplay does not
/// prevent it: it is when somebody starts to write. The help is then left for the next opening of
/// the mode, and stays reachable from the menu.
bool ocptEditorCanOpenHelp({required bool isReadOnly, required bool isRawMode}) =>
    !isReadOnly && !isRawMode;

/// Make the pages of the help of the screenplay mode, worded and drawn for the layout the width of
/// the screen calls for: writing with Enter and Tab, the type of a block, the notes (left out on a
/// phone, where nothing offers to insert one) and finding and laying out.
///
/// [context] is the context of the dialog, whose width is the one of the window. The block type
/// control is the dropdown of the toolbar on a wide window and the `Format` button on a compact
/// one; a phone has no page simulation, so its words do not name it.
List<OcptModeHelpPage> ocptEditorHelpPagesOf(BuildContext context) {
  final tr = Tr.of(context);
  final width = MediaQuery.sizeOf(context).width;
  final isPhone = ocptIsPhoneWidth(width);
  final isCompact = ocptIsCompactWidth(width);

  final blockTypeBody = isCompact
      ? tr.editorHelpBlockTypeBodyCompact(
          tr.editorFormatMenuTooltip,
          tr.editorContextMenuBlockTypeSubmenu,
        )
      : tr.editorHelpBlockTypeBodyWide(tr.editorBlockTypeDropdownTooltip);
  final findBody = isPhone
      ? tr.editorHelpFindBodyPhone
      : tr.editorHelpFindBody(tr.editorTogglePageSimulationAction);

  // Raw Fountain editing exists above a phone's width, and the three pages that follow the first
  // describe styled editing: the first says so there, where a reader may be in the other mode.
  final typingBody = isCompact ? tr.editorHelpTypingBodyCompact : tr.editorHelpTypingBodyWide;

  return [
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(
        margin: EdgeInsets.zero,
        child: OcptEditorHelpTypingDrawing(),
      ),
      title: tr.editorHelpTypingTitle,
      body: isPhone ? typingBody : '$typingBody ${tr.editorHelpStyledEditingSentence}',
    ),
    OcptModeHelpPage(
      drawing: OcptModeHelpFramed(
        margin: EdgeInsets.zero,
        child: OcptEditorHelpBlockTypeDrawing(isWide: !isCompact),
      ),
      title: tr.editorHelpBlockTypeTitle,
      body: blockTypeBody,
    ),
    if (!isPhone)
      OcptModeHelpPage(
        drawing: const OcptModeHelpFramed(
          margin: EdgeInsets.zero,
          child: OcptEditorHelpNotesDrawing(),
        ),
        title: tr.editorHelpNotesTitle,
        body: tr.editorHelpNotesBody(tr.editorContextMenuInsertNoteAction),
      ),
    OcptModeHelpPage(
      drawing: OcptModeHelpFramed(
        margin: EdgeInsets.zero,
        child: OcptEditorHelpFindDrawing(hasPageSimulation: !isPhone),
      ),
      title: tr.editorHelpFindTitle,
      body: findBody,
    ),
  ];
}
