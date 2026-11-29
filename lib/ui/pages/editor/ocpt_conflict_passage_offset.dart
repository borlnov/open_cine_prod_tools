// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';

/// Get the offset in [text] of the first character of the passage of [group], the place `Go to the
/// passage` puts the caret: where the passage standing in the text is found, or the line the card
/// was detected at when it is not.
int ocptConflictPassageOffset({required String text, required OcptConflictGroup group}) {
  final span = ocptLocatePassage(
    text: text,
    passage: group.currentText,
    contextBefore: group.contextBefore,
    contextAfter: group.contextAfter,
    hintLine: group.startLine,
  );
  final line = span?.start ?? group.startLine;
  var offset = 0;
  for (final lineText in text.split('\n').take(line)) {
    offset += lineText.length + 1;
  }

  return offset > text.length ? text.length : offset;
}
