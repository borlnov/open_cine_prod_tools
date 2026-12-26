// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_import_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_card_choice_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_card_choice_section.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_manifest.dart';
import 'package:open_cine_prod_tools/types/ocpt_home_import_kind.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_card_choice_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

/// The modal the home header's `Import…` action opens: two cards, `A project` (`.ocptz`) and
/// `A screenplay` (a `.fountain`, an `.fdx` or a `.celtx`), named side by side where somebody
/// comparing the two gestures can see them together.
///
/// The import flavour of [OcptCardChoiceDialog], exactly as `OcptWorkspaceExportDialog` is its
/// export flavour: it owns the wording of its own two cards and nothing else, in one section with
/// no heading — the dialog's own message already says what the two cards are for.
class OcptHomeImportDialog extends StatelessWidget {
  /// The screenplay card's own format line, naming every extension the open dialog accepts.
  ///
  /// Read from [OcptScriptImportService.importableExtensions] rather than spelled out, so the card
  /// cannot come to promise a format the selector filters out, or the other way round. Enumerated
  /// with plain commas rather than the middle dot the app's other lists use: three extensions is
  /// the longest this slot has ever had to hold, and the separator is what has to give for them to
  /// sit on the card's one line next to its title.
  static final _screenplayFormatLabel = OcptScriptImportService.importableExtensions
      .map((extension) => ".$extension")
      .join(", ");

  /// Class constructor
  const OcptHomeImportDialog({super.key});

  /// Build the home import dialog as an [OcptCardChoiceDialog].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptCardChoiceDialog<OcptHomeImportKind>(
      title: tr.homeImportDialogTitle,
      message: tr.homeImportDialogMessage,
      sections: [
        OcptCardChoiceSection<OcptHomeImportKind>(
          entries: [
            OcptCardChoiceEntry<OcptHomeImportKind>(
              value: OcptHomeImportKind.project,
              title: tr.homeImportProjectTitle,
              description: tr.homeImportProjectDescription,
              formatLabel: ".$ocptPackageFileExtension",
            ),
            OcptCardChoiceEntry<OcptHomeImportKind>(
              value: OcptHomeImportKind.screenplay,
              title: tr.homeImportScreenplayTitle,
              description: tr.homeImportScreenplayDescription,
              formatLabel: _screenplayFormatLabel,
            ),
          ],
        ),
      ],
    );
  }

  /// Show the dialog and return the kind of import the user picked, or null if they cancelled it
  /// or picked no card at all.
  static Future<OcptHomeImportKind?> show(BuildContext context) =>
      ocptShowPopupDialog<OcptHomeImportKind>(
        context,
        builder: (context) => const OcptHomeImportDialog(),
      );
}
