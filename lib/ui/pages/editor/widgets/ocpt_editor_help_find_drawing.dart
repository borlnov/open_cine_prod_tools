// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_popup.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_toolbar_menu_item_label.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shortcut_labels.dart';

/// The drawing of the fourth page of the help of the screenplay mode: the `⋮` button of the
/// toolbar and the entries of its menu that find and lay out, as the menu words them.
class OcptEditorHelpFindDrawing extends StatelessWidget {
  /// Whether the menu has the `Page simulation` entry, which a phone does not show anything of.
  final bool hasPageSimulation;

  /// Class constructor
  const OcptEditorHelpFindDrawing({super.key, required this.hasPageSimulation});

  /// Build the button over the entries of the menu.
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
          const Icon(Icons.more_vert, size: 22),
          Flexible(
            child: OcptModeHelpPopup(
              children: [
                PopupMenuItem<void>(
                  height: 32,
                  child: OcptToolbarMenuItemLabel(
                    label: tr.editorFindAction,
                    shortcut: ocptPrimaryShortcutLabel("F"),
                  ),
                ),
                PopupMenuItem<void>(
                  height: 32,
                  child: OcptToolbarMenuItemLabel(
                    label: tr.editorFindAndReplaceAction,
                    shortcut: ocptPrimaryShortcutLabel("H"),
                  ),
                ),
                if (hasPageSimulation)
                  CheckedPopupMenuItem<void>(
                    height: 32,
                    checked: true,
                    child: Text(tr.editorTogglePageSimulationAction),
                  ),
                PopupMenuItem<void>(height: 32, child: Text(tr.editorPageSetupAction)),
                PopupMenuItem<void>(height: 32, child: Text(tr.editorTitlePageAction)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
