// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_caret_mapping.dart';

/// Get the selection the raw field holds once its text [previousText], which [previous] was a
/// selection of, is replaced by [text].
///
/// A text that arrives while someone writes ([isStoredText]: another replica's, merged) keeps the
/// caret on the same place of the text: what moved is mapped, not reset. Any other reload keeps the
/// selection when it still fits in the new text, and goes back to the start otherwise.
TextSelection ocptSelectionAfterReload({
  required TextSelection previous,
  required String previousText,
  required String text,
  required bool isStoredText,
}) {
  if (previous.isValid && isStoredText) {
    return TextSelection(
      baseOffset: ocptMapCaretOffset(from: previousText, to: text, offset: previous.baseOffset),
      extentOffset: ocptMapCaretOffset(from: previousText, to: text, offset: previous.extentOffset),
    );
  }

  return previous.isValid && previous.end <= text.length
      ? previous
      : const TextSelection.collapsed(offset: 0);
}
