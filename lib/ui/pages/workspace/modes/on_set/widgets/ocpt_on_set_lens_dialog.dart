// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_dialog.dart';

/// Ask for the lens mounted on a camera, with the lenses the project already knows proposed as
/// chips over the field, and answer the text chosen or typed, or null when the dialog was
/// dismissed.
///
/// [initialText] is the lens mounted, or the one the shot list plans when none is mounted yet:
/// nothing is written until the dialog is confirmed.
Future<String?> ocptOnSetAskLens(
  BuildContext context, {
  required String initialText,
  required List<String> knownLenses,
}) {
  final tr = Tr.of(context);

  return OcptOnSetTextDialog.show(
    context,
    title: tr.onSetLensDialogTitle,
    label: tr.onSetLensLabel,
    initialText: initialText,
    suggestions: knownLenses,
  );
}
