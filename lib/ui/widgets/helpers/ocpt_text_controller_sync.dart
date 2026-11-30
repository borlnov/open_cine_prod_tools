// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';

/// Show [text] in [controller], which a value changed elsewhere (a decision about a conflict, a
/// change another device sent) asks for, and keep the caret where it was, only moved back inside
/// the new text when that is shorter.
///
/// Assigning `controller.text` instead would drop the selection, and a field the person is typing
/// in would lose its caret. Nothing is done when [text] is already shown.
void ocptShowExternalText(TextEditingController controller, String text) {
  if (controller.text == text) {
    return;
  }

  final selection = controller.selection;
  controller.value = TextEditingValue(
    text: text,
    selection: selection.isValid
        ? TextSelection(
            baseOffset: selection.baseOffset.clamp(0, text.length),
            extentOffset: selection.extentOffset.clamp(0, text.length),
          )
        : const TextSelection.collapsed(offset: -1),
  );
}
