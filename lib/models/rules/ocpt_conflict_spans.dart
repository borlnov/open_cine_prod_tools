// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';

/// Where the passage of an open conflict stands in the text being edited: what the margin bar and
/// the highlight of the raw mode are drawn from.
class OcptConflictSpan {
  /// The id of the card the passage belongs to.
  final String groupId;

  /// The index of the first line of the passage.
  final int startLine;

  /// The number of lines of the passage, at least one (a passage the kept side deleted is drawn
  /// at the line it was deleted from).
  final int lineCount;

  /// The offset of the first character of the passage.
  final int startOffset;

  /// The offset just after the last character of the passage, its line break excluded.
  final int endOffset;

  /// Class constructor
  const OcptConflictSpan({
    required this.groupId,
    required this.startLine,
    required this.lineCount,
    required this.startOffset,
    required this.endOffset,
  });
}

/// Find where each open card of [groups] about the screenplay [screenplayId] (any screenplay when
/// null) has its passage in
/// [text], leaving out those whose passage cannot be found any more and the cards that are about a
/// whole text, which no passage stands for.
List<OcptConflictSpan> ocptConflictSpans({
  required String text,
  required String? screenplayId,
  required Iterable<OcptConflictGroup> groups,
}) {
  final lines = text.split('\n');
  final lineStarts = <int>[];
  var offset = 0;
  for (final line in lines) {
    lineStarts.add(offset);
    offset += line.length + 1;
  }

  final spans = <OcptConflictSpan>[];
  for (final group in groups) {
    if (!group.isOpen ||
        group.isFullText ||
        !group.isPresentKnown ||
        (screenplayId != null && group.screenplayId != screenplayId)) {
      continue;
    }

    final span = ocptLocatePassage(
      text: text,
      passage: group.currentText,
      contextBefore: group.contextBefore,
      contextAfter: group.contextAfter,
      hintLine: group.startLine,
      lines: lines,
    );
    if (span == null) {
      continue;
    }

    final startLine = span.start.clamp(0, lines.length - 1);
    final count = span.length < 1 ? 1 : span.length;
    final lastLine = (startLine + count - 1).clamp(0, lines.length - 1);
    spans.add(
      OcptConflictSpan(
        groupId: group.id,
        startLine: startLine,
        lineCount: lastLine - startLine + 1,
        startOffset: lineStarts[startLine],
        endOffset: lineStarts[lastLine] + lines[lastLine].length,
      ),
    );
  }

  return spans;
}

/// Tell whether replacing the text [before] with [after] changed the line [line] of [before], or
/// the place just before or after it: what says that a merge touched the passage under a caret.
bool ocptChangedAroundLine({required String before, required String after, required int line}) {
  if (before == after) {
    return false;
  }

  final a = before.split('\n');
  final b = after.split('\n');
  var prefix = 0;
  while (prefix < a.length && prefix < b.length && a[prefix] == b[prefix]) {
    prefix++;
  }

  var suffix = 0;
  while (suffix < a.length - prefix &&
      suffix < b.length - prefix &&
      a[a.length - 1 - suffix] == b[b.length - 1 - suffix]) {
    suffix++;
  }

  // The lines of [before] from [prefix] up to the last one that differs.
  final changedEnd = a.length - suffix;

  return line >= prefix && line <= changedEnd;
}
