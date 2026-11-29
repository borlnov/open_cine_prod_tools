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

/// Find the passage [passage] of [text], the lines a merge kept, or answer null when it is not
/// there any more or cannot be told from another place.
///
/// The passage is found by its **text**: the context it was kept with ([contextBefore],
/// [contextAfter]) and the line it started on ([hintLine]) only choose between several
/// occurrences, since both move with every edit around it (a neighbouring heading renumbered, an
/// adjacent resolution). One occurrence is accepted whatever its context. With several, the one
/// whose context matches best wins, then the one nearest the hint; a tie is refused rather than
/// guessed, so a wrong occurrence is never replaced. An empty passage (the kept side deleted it)
/// is only a place between two lines: it needs one full context side to be found. [lines], when
/// given, are the lines of [text] already split.
OcptPassageSpan? ocptLocatePassage({
  required String text,
  required String passage,
  required String contextBefore,
  required String contextAfter,
  required int hintLine,
  List<String>? lines,
}) {
  lines ??= text.split('\n');
  final before = contextBefore.isEmpty ? const <String>[] : contextBefore.split('\n');
  final after = contextAfter.isEmpty ? const <String>[] : contextAfter.split('\n');
  final passageLines = passage.split('\n');
  final isEmpty = passage.isEmpty;

  // An empty passage is either no line at all or one blank line.
  final candidates = isEmpty ? [<String>[], passageLines] : [passageLines];

  final found = <({OcptPassageSpan span, int score})>[];
  for (final candidate in candidates) {
    for (var start = 0; start + candidate.length <= lines.length; start++) {
      if (!_matches(lines, start, candidate)) {
        continue;
      }

      final beforeScore = _runBefore(lines, start, before);
      final afterScore = _runAfter(lines, start + candidate.length, after);
      final hasFullSide =
          (before.isNotEmpty && beforeScore == before.length) ||
          (after.isNotEmpty && afterScore == after.length);
      if (isEmpty && !hasFullSide) {
        continue;
      }

      found.add((
        span: OcptPassageSpan(start: start, length: candidate.length),
        score: beforeScore + afterScore,
      ));
    }
  }

  if (found.isEmpty) {
    return null;
  }
  if (found.length == 1 && !isEmpty) {
    return found.single.span;
  }

  final best = found.map((entry) => entry.score).reduce((a, b) => a > b ? a : b);
  final top = [
    for (final entry in found)
      if (entry.score == best) entry.span,
  ]..sort((a, b) => (a.start - hintLine).abs().compareTo((b.start - hintLine).abs()));
  if (top.length > 1 && (top[0].start - hintLine).abs() == (top[1].start - hintLine).abs()) {
    return null;
  }

  return top.first;
}

/// Count how many of the last lines of [context] are the lines just before [start] in [lines],
/// from the nearest outward.
int _runBefore(List<String> lines, int start, List<String> context) {
  var count = 0;
  while (count < context.length &&
      start - 1 - count >= 0 &&
      lines[start - 1 - count] == context[context.length - 1 - count]) {
    count++;
  }

  return count;
}

/// Count how many of the first lines of [context] are the lines from [start] on in [lines].
int _runAfter(List<String> lines, int start, List<String> context) {
  var count = 0;
  while (count < context.length &&
      start + count < lines.length &&
      lines[start + count] == context[count]) {
    count++;
  }

  return count;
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
