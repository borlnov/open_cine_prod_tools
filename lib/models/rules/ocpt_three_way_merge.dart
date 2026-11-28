// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_line_diff.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_three_way_merge_hunk.dart';

/// A line-based three-way (diff3) merge of a screenplay's Fountain text — the one column that
/// `docs/architecture/sync.md` reconciles by comparing the *content* of two diverging edits against
/// their common ancestor, rather than picking one side outright the way every other synchronised
/// column does (`OcptMergeService`).
///
/// This file is a pure, dependency-free function over three plain strings: it knows nothing about
/// `screenplays`, `OcptProjectDatabase` or the sync engine at all — `OcptScreenplayMergeService` is
/// what wires it to the database and to the revisions. Keeping it here, in `lib/models/rules/`, is
/// what lets it be tested with no database, exactly like `ocpt_fractional_key.dart`.
///
/// [ocptThreeWayMerge] is either clean ([OcptCleanThreeWayMerge]), exactly when the two sides never
/// touch the same region of the base text, or a [OcptThreeWayMergeConflict] carrying every region
/// they changed differently **and** every clean region around them, so a caller keeps one side of
/// each overlap and still gets every other change of both.
sealed class OcptThreeWayMergeResult extends Equatable {
  /// Class constructor
  const OcptThreeWayMergeResult();
}

/// `ocptThreeWayMerge` found no overlapping edit: `mergedText` combines every non-overlapping
/// change from both diverging sides onto their common ancestor, and can be written back as the new
/// document text outright.
final class OcptCleanThreeWayMerge extends OcptThreeWayMergeResult {
  /// The merged text: the common ancestor with every clean change from either side applied, lines
  /// rejoined with `\n`.
  final String mergedText;

  /// Create a clean merge result.
  const OcptCleanThreeWayMerge(this.mergedText);

  /// Describe this [OcptCleanThreeWayMerge] for debugging and logging.
  @override
  String toString() => 'OcptCleanThreeWayMerge(mergedText: $mergedText)';

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [mergedText];
}

/// One piece of a conflicting merge, in document order: either lines both sides agree on after
/// merging, or the index of one of the conflict's hunks.
class OcptThreeWayMergeChunk extends Equatable {
  /// The merged lines of a clean region, or null when this chunk stands for a hunk.
  final List<String>? lines;

  /// The index, in [OcptThreeWayMergeConflict.hunks], of the overlapping region this chunk stands
  /// for, or null when it is a clean region.
  final int? hunkIndex;

  /// Create the chunk of a clean region.
  const OcptThreeWayMergeChunk.clean(List<String> this.lines) : hunkIndex = null;

  /// Create the chunk standing for the hunk number [hunkIndex].
  const OcptThreeWayMergeChunk.hunk(int this.hunkIndex) : lines = null;

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [lines, hunkIndex];
}

/// A hunk of a conflict once one side was kept: what was kept, where it landed, and the lines
/// around it.
class OcptResolvedMergeHunk extends Equatable {
  /// The hunk this stands for.
  final OcptThreeWayMergeHunk hunk;

  /// The index of the first line of the kept passage in the resolved text.
  final int startLine;

  /// The lines just before the kept passage in the resolved text, at most
  /// [OcptThreeWayMergeConflict.contextLines].
  final List<String> contextBefore;

  /// The lines just after the kept passage in the resolved text, at most
  /// [OcptThreeWayMergeConflict.contextLines].
  final List<String> contextAfter;

  /// Create a resolved hunk.
  const OcptResolvedMergeHunk({
    required this.hunk,
    required this.startLine,
    required this.contextBefore,
    required this.contextAfter,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [hunk, startLine, contextBefore, contextAfter];
}

/// A conflict whose one side was kept: the whole merged text, and the hunks it holds.
class OcptResolvedThreeWayMerge extends Equatable {
  /// The merged text, with every overlapping region replaced by the kept side's lines.
  final String text;

  /// The overlapping regions, in document order.
  final List<OcptResolvedMergeHunk> hunks;

  /// Create a resolved merge.
  const OcptResolvedThreeWayMerge({required this.text, required this.hunks});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [text, hunks];
}

/// `ocptThreeWayMerge` found at least one region both sides changed differently: [hunks] is every
/// one of those overlapping regions, in document order, and [chunks] the whole merge in document
/// order, clean regions included. [resolve] keeps one side of each hunk and rebuilds the text.
final class OcptThreeWayMergeConflict extends OcptThreeWayMergeResult {
  /// How many lines [resolve] keeps on each side of a hunk as its context.
  static const contextLines = 3;

  /// Every base region the two diverging sides changed differently, in document order.
  final List<OcptThreeWayMergeHunk> hunks;

  /// The whole merge in document order: the clean regions, and one chunk for each of [hunks].
  final List<OcptThreeWayMergeChunk> chunks;

  /// Create a conflict result. [hunks] is never empty — that is exactly what makes this a
  /// [OcptThreeWayMergeConflict] rather than an [OcptCleanThreeWayMerge].
  const OcptThreeWayMergeConflict(this.hunks, {this.chunks = const []});

  /// Build the text of this merge keeping the left side of every hunk when [leftWins], else the
  /// right side, and answer it with where each hunk landed and its context.
  ///
  /// The choice is the caller's and depends on nothing local, so the two replicas that merge the
  /// same two texts rebuild the very same text.
  OcptResolvedThreeWayMerge resolve({required bool leftWins}) {
    final lines = <String>[];
    final starts = <int>[];
    final lengths = <int>[];
    for (final chunk in chunks) {
      final hunkIndex = chunk.hunkIndex;
      if (hunkIndex == null) {
        lines.addAll(chunk.lines!);
      } else {
        final hunk = hunks[hunkIndex];
        final kept = leftWins ? hunk.leftLines : hunk.rightLines;
        starts.add(lines.length);
        lengths.add(kept.length);
        lines.addAll(kept);
      }
    }

    final resolved = <OcptResolvedMergeHunk>[
      for (var i = 0; i < starts.length; i++)
        OcptResolvedMergeHunk(
          hunk: hunks[i],
          startLine: starts[i],
          contextBefore: lines.sublist(
            starts[i] > contextLines ? starts[i] - contextLines : 0,
            starts[i],
          ),
          contextAfter: lines.sublist(
            starts[i] + lengths[i],
            starts[i] + lengths[i] + contextLines > lines.length
                ? lines.length
                : starts[i] + lengths[i] + contextLines,
          ),
        ),
    ];

    return OcptResolvedThreeWayMerge(text: lines.join('\n'), hunks: resolved);
  }

  /// Describe this [OcptThreeWayMergeConflict] for debugging and logging.
  @override
  String toString() => 'OcptThreeWayMergeConflict(hunks: $hunks)';

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [hunks, chunks];
}

/// Merge [left] and [right], two texts that independently diverged from their common ancestor
/// [base], line by line.
///
/// ## The algorithm
///
/// [base], [left] and [right] are each split into lines on `\n` (so a trailing newline round-trips
/// as the trailing empty element `String.split` itself already produces, and joining the result
/// back with `\n` reproduces the original text exactly when nothing changed). The merge itself is
/// the classic "diff3" construction:
///
/// 1. Compute the matching blocks — runs of lines common to both sides, aligned in order — between
///    [base] and [left], and separately between [base] and [right] (see [ocptMatchingLineBlocks]).
/// 2. A base line is an **anchor** when it sits inside a matching block on *both* sides at once: a
///    line neither edit touched, which is therefore identical across all three texts.
/// 3. Between two consecutive anchors sits a **gap**: the base lines there, and whichever lines
///    [left] and [right] hold in the corresponding span. Comparing the three spans of one gap is
///    the whole of the merge decision:
///    - neither side changed it: nothing to do;
///    - only [left] changed it: the [left] span wins;
///    - only [right] changed it: the [right] span wins;
///    - both changed it to the very **same** lines: no conflict — the identical edit wins;
///    - both changed it to something different: a genuine conflict, recorded as one
///      [OcptThreeWayMergeHunk] rather than resolved.
///
/// The whole merge is clean ([OcptCleanThreeWayMerge]) exactly when no gap conflicts; otherwise it
/// is a [OcptThreeWayMergeConflict], carrying the hunks **and** the clean gaps around them, so the
/// caller can keep one side of each hunk and lose nothing else.
///
/// The merge is symmetric: swapping [left] and [right] swaps the two sides of every hunk and
/// changes nothing else.
///
/// ## Cost
///
/// The common prefix and suffix of each side are matched for free and the longest-common-
/// subsequence table only covers the lines between them, so the cost follows the size of the edit
/// and not that of the screenplay; the table is capped (see [ocptLineDiffMaxTableCells]).
OcptThreeWayMergeResult ocptThreeWayMerge({
  required String base,
  required String left,
  required String right,
}) {
  final baseLines = base.split('\n');
  final leftLines = left.split('\n');
  final rightLines = right.split('\n');

  final leftIndexOfBase = _matchedIndexByBaseIndex(baseLines, leftLines);
  final rightIndexOfBase = _matchedIndexByBaseIndex(baseLines, rightLines);

  final chunks = <OcptThreeWayMergeChunk>[];
  final hunks = <OcptThreeWayMergeHunk>[];
  final pending = <String>[];

  void flushPending() {
    if (pending.isNotEmpty) {
      chunks.add(OcptThreeWayMergeChunk.clean(List.of(pending)));
      pending.clear();
    }
  }

  var lastAnchorBase = -1;
  var lastAnchorLeft = -1;
  var lastAnchorRight = -1;

  void processGap(int baseEnd, int leftEnd, int rightEnd) {
    final baseChunk = baseLines.sublist(lastAnchorBase + 1, baseEnd);
    final leftChunk = leftLines.sublist(lastAnchorLeft + 1, leftEnd);
    final rightChunk = rightLines.sublist(lastAnchorRight + 1, rightEnd);

    if (ocptLinesEqual(leftChunk, baseChunk) && ocptLinesEqual(rightChunk, baseChunk)) {
      pending.addAll(baseChunk);
    } else if (ocptLinesEqual(leftChunk, baseChunk)) {
      // Only the right side touched this region.
      pending.addAll(rightChunk);
    } else if (ocptLinesEqual(rightChunk, baseChunk)) {
      // Only the left side touched this region.
      pending.addAll(leftChunk);
    } else if (ocptLinesEqual(leftChunk, rightChunk)) {
      // Both sides made the very same change independently: not a conflict.
      pending.addAll(leftChunk);
    } else {
      flushPending();
      chunks.add(OcptThreeWayMergeChunk.hunk(hunks.length));
      hunks.add(
        OcptThreeWayMergeHunk(baseLines: baseChunk, leftLines: leftChunk, rightLines: rightChunk),
      );
    }
  }

  for (var i = 0; i < baseLines.length; i++) {
    final leftIndex = leftIndexOfBase[i];
    final rightIndex = rightIndexOfBase[i];
    if (leftIndex == null || rightIndex == null) {
      continue;
    }

    // Always process the gap since the previous anchor, even when it is empty on the base side:
    // a pure insertion (on either side) skips no base line at all, yet still has to be captured as
    // a non-empty left-only or right-only chunk here.
    processGap(i, leftIndex, rightIndex);

    pending.add(baseLines[i]);
    lastAnchorBase = i;
    lastAnchorLeft = leftIndex;
    lastAnchorRight = rightIndex;
  }

  processGap(baseLines.length, leftLines.length, rightLines.length);
  flushPending();

  if (hunks.isNotEmpty) {
    return OcptThreeWayMergeConflict(hunks, chunks: chunks);
  }

  return OcptCleanThreeWayMerge([for (final chunk in chunks) ...chunk.lines!].join('\n'));
}

/// Get, for every index of [base], that sits inside a matching block shared with [other] (see
/// [ocptMatchingLineBlocks]), the corresponding index into [other] — `null` for a [base] index
/// [other] does not hold unchanged, which is exactly the set of base lines this side of the merge
/// touched.
List<int?> _matchedIndexByBaseIndex(List<String> base, List<String> other) {
  final result = List<int?>.filled(base.length, null);
  for (final block in ocptMatchingLineBlocks(base, other)) {
    for (var offset = 0; offset < block.length; offset++) {
      result[block.baseStart + offset] = block.otherStart + offset;
    }
  }
  return result;
}
