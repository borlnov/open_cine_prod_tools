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

/// How many characters make a one-line passage distinctive enough to be found without context.
const _ocptDistinctivePassageLength = 40;

/// Find the passage [passage] of [text], the lines a merge kept, or answer null when it is not
/// there any more or cannot be told from another place.
///
/// The passage is found by its **text**, and by its surroundings: an occurrence needs at least one
/// non-blank line of [contextBefore] or [contextAfter] next to it (blank lines match anywhere and
/// count for nothing), unless it is the only one and distinctive (several non-blank lines, or
/// [_ocptDistinctivePassageLength] characters). So a short line the author rewrote cannot be
/// mistaken for another place saying the same ("Oui."). With several occurrences the best context
/// wins, then the one nearest [hintLine]; a tie is refused rather than guessed, so a wrong
/// occurrence is never replaced. An empty passage (the kept side deleted it) is only a place
/// between two lines: it needs one full context side with a non-blank line. [lines], when given,
/// are the lines of [text] already split.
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
  final isDistinctive =
      passageLines.where((line) => line.trim().isNotEmpty).length > 1 ||
      passage.length >= _ocptDistinctivePassageLength;

  // An empty passage is either no line at all or one blank line.
  final candidates = isEmpty ? [<String>[], passageLines] : [passageLines];

  final found = <({OcptPassageSpan span, int score})>[];
  for (final candidate in candidates) {
    for (var start = 0; start + candidate.length <= lines.length; start++) {
      if (!_matches(lines, start, candidate)) {
        continue;
      }

      final beforeRun = _runBefore(lines, start, before);
      final afterRun = _runAfter(lines, start + candidate.length, after);
      final hasFullSide =
          (before.isNotEmpty && beforeRun.count == before.length && beforeRun.nonBlank > 0) ||
          (after.isNotEmpty && afterRun.count == after.length && afterRun.nonBlank > 0);
      if (isEmpty && !hasFullSide) {
        continue;
      }

      found.add((
        span: OcptPassageSpan(start: start, length: candidate.length),
        score: beforeRun.nonBlank + afterRun.nonBlank,
      ));
    }
  }

  if (found.isEmpty) {
    return null;
  }

  final best = found.map((entry) => entry.score).reduce((a, b) => a > b ? a : b);
  if (!isEmpty && best == 0 && !(found.length == 1 && isDistinctive)) {
    return null;
  }

  final top = [
    for (final entry in found)
      if (entry.score == best) entry.span,
  ]..sort((a, b) => (a.start - hintLine).abs().compareTo((b.start - hintLine).abs()));
  if (top.length > 1 && (top[0].start - hintLine).abs() == (top[1].start - hintLine).abs()) {
    return null;
  }

  return top.first;
}

/// Count how many of the last lines of [context] are the lines just before [start] in [lines], from
/// the nearest outward, and how many of them are not blank.
({int count, int nonBlank}) _runBefore(List<String> lines, int start, List<String> context) {
  var count = 0;
  var nonBlank = 0;
  while (count < context.length &&
      start - 1 - count >= 0 &&
      lines[start - 1 - count] == context[context.length - 1 - count]) {
    if (context[context.length - 1 - count].trim().isNotEmpty) {
      nonBlank++;
    }
    count++;
  }

  return (count: count, nonBlank: nonBlank);
}

/// Count how many of the first lines of [context] are the lines from [start] on in [lines], and how
/// many of them are not blank.
({int count, int nonBlank}) _runAfter(List<String> lines, int start, List<String> context) {
  var count = 0;
  var nonBlank = 0;
  while (count < context.length &&
      start + count < lines.length &&
      lines[start + count] == context[count]) {
    if (context[count].trim().isNotEmpty) {
      nonBlank++;
    }
    count++;
  }

  return (count: count, nonBlank: nonBlank);
}

/// How many lines a passage rewritten since may hold for [ocptLocateGap] to find it.
const ocptMaxGapLines = 30;

/// Find the gap [contextBefore] and [contextAfter] surround in [text]: the lines between the first
/// place the whole of the lines before are followed, further down, by the whole of the lines after,
/// whatever they hold. What stands there is where a passage that was rewritten since (and so found
/// by no text) was. Answers null when either side is empty or blank (nothing to tell the place
/// from another), or when several places fit equally near [hintLine].
///
/// The gap holds at most [ocptMaxGapLines] lines: short lines repeat all along a screenplay (a
/// character cue), and a side found again pages further down would have an edit replace everything
/// in between.
OcptPassageSpan? ocptLocateGap({
  required String text,
  required String contextBefore,
  required String contextAfter,
  required int hintLine,
}) {
  final before = contextBefore.isEmpty ? const <String>[] : contextBefore.split('\n');
  final after = contextAfter.isEmpty ? const <String>[] : contextAfter.split('\n');
  if (before.every((line) => line.trim().isEmpty) || after.every((line) => line.trim().isEmpty)) {
    return null;
  }

  final lines = text.split('\n');
  final found = <OcptPassageSpan>[];
  for (var start = before.length; start <= lines.length; start++) {
    if (!_matches(lines, start - before.length, before)) {
      continue;
    }

    for (
      var end = start;
      end - start <= ocptMaxGapLines && end + after.length <= lines.length;
      end++
    ) {
      if (_matches(lines, end, after)) {
        found.add(OcptPassageSpan(start: start, length: end - start));
        break;
      }
    }
  }

  if (found.isEmpty) {
    return null;
  }

  found.sort((a, b) => (a.start - hintLine).abs().compareTo((b.start - hintLine).abs()));
  if (found.length > 1 && (found[0].start - hintLine).abs() == (found[1].start - hintLine).abs()) {
    return null;
  }

  return found.first;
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
