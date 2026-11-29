// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Where a passage stands in a text: the lines [start] to [start] + [length], exclusive.
class OcptPassageSpan {
  /// The index of the first line of the passage.
  final int start;

  /// The number of lines of the passage, zero for a place between two lines.
  final int length;

  /// Class constructor
  const OcptPassageSpan({required this.start, required this.length});
}

/// Find the passage [passage] of [text], the lines a merge kept, between the [contextBefore] and
/// the [contextAfter] it was kept with, or answer null when it is not there any more.
///
/// The conflict records the line the passage started on, but that line moves with every edit above
/// it, so it is only a hint ([hintLine]): the passage is found by its **text and its context**, and
/// when several places fit the one nearest the hint is taken. A passage that was edited since, or
/// whose neighbours were, is not found: the caller then withholds the action that needs it rather
/// than replace something else.
OcptPassageSpan? ocptLocatePassage({
  required String text,
  required String passage,
  required String contextBefore,
  required String contextAfter,
  required int hintLine,
}) {
  final lines = text.split('\n');
  final before = contextBefore.isEmpty ? const <String>[] : contextBefore.split('\n');
  final after = contextAfter.isEmpty ? const <String>[] : contextAfter.split('\n');
  final passageLines = passage.split('\n');

  // An empty passage is either no line at all or one blank line.
  final candidates = passage.isEmpty ? [<String>[], passageLines] : [passageLines];

  OcptPassageSpan? best;
  var bestDistance = 0;
  for (final candidate in candidates) {
    for (
      var start = before.length;
      start + candidate.length + after.length <= lines.length;
      start++
    ) {
      if (!_matches(lines, start - before.length, before) ||
          !_matches(lines, start, candidate) ||
          !_matches(lines, start + candidate.length, after)) {
        continue;
      }

      final distance = (start - hintLine).abs();
      if (best == null || distance < bestDistance) {
        best = OcptPassageSpan(start: start, length: candidate.length);
        bestDistance = distance;
      }
    }
  }

  return best;
}

/// Replace the lines of [span] in [text] with [replacement], and answer the new text.
String ocptReplacePassage({
  required String text,
  required OcptPassageSpan span,
  required String replacement,
}) {
  final lines = text.split('\n');
  final replaced = [
    ...lines.take(span.start),
    if (replacement.isNotEmpty) ...replacement.split('\n'),
    ...lines.skip(span.start + span.length),
  ];

  return replaced.join('\n');
}

/// Tell whether [lines] holds [expected] from index [start].
bool _matches(List<String> lines, int start, List<String> expected) {
  if (start < 0 || start + expected.length > lines.length) {
    return false;
  }

  for (var i = 0; i < expected.length; i++) {
    if (lines[start + i] != expected[i]) {
      return false;
    }
  }

  return true;
}
