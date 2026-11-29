// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_revision_graph.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_three_way_merge.dart';

/// What one step of [ocptMergeFrontier] set aside: a passage both sides changed differently, or a
/// whole text for want of a common ancestor.
class OcptFrontierConflict {
  /// The id of the conflict, derived from the step and the passage.
  final String id;

  /// Tell whether this is a whole text rather than a passage.
  final bool isFullText;

  /// The revision the step merged into the ones before it.
  final String leafId;

  /// The id of the step, derived from the revisions it merged: shared by the conflicts of one step.
  final String stepId;

  /// The index of the first line of the kept passage in the text the step produced.
  final int startLine;

  /// The passage as the common ancestor held it (empty for a whole text).
  final String baseText;

  /// The passage that was kept (empty for a whole text).
  final String winnerText;

  /// The passage, or whole text, that was set aside.
  final String loserText;

  /// The lines before the kept passage, joined with `\n`.
  final String contextBefore;

  /// The lines after the kept passage, joined with `\n`.
  final String contextAfter;

  /// The authorship of the side that was kept.
  final OcptRevisionNode winner;

  /// The authorship of the side that was set aside.
  final OcptRevisionNode loser;

  /// The revisions of the side that was kept: everything reachable from it that the other side
  /// does not also reach, so the common ancestors are in neither. Empty for a whole text.
  final Set<String> winnerSide;

  /// The revisions of the side that was set aside, as [winnerSide] reads for the kept one.
  final Set<String> loserSide;

  /// Class constructor
  const OcptFrontierConflict({
    required this.id,
    required this.isFullText,
    required this.leafId,
    required this.stepId,
    required this.startLine,
    required this.baseText,
    required this.winnerText,
    required this.loserText,
    required this.contextBefore,
    required this.contextAfter,
    required this.winner,
    required this.loser,
    this.winnerSide = const {},
    this.loserSide = const {},
  });
}

/// The text of a set of leaves of the history merged into one, and what the merge set aside.
class OcptFrontierMerge {
  /// The merged text.
  final String text;

  /// The conflicts of every step of the merge, in order.
  final List<OcptFrontierConflict> conflicts;

  /// Class constructor
  const OcptFrontierMerge({required this.text, required this.conflicts});
}

/// Merge the leaves [frontier] of the history [graph] into one text, reading the text of a
/// revision through [textOf], or answer null when a text it needs, a leaf's or a common
/// ancestor's, is not available.
///
/// This is how a replica holding several leaves has one text: **nothing is written for the
/// merge**, the text is a function of the revisions alone, so the replicas that hold the same
/// revisions hold the same text whatever order they received them in and however often they
/// compute it. The leaves are taken in id order and merged one into the next. A revision an author
/// then writes over the whole frontier lists every leaf as a parent, which is what removes them
/// from everyone's frontier.
///
/// Each step is a three-way merge ([ocptThreeWayMerge]) against the maximal common ancestors of
/// what was merged so far and the next leaf (one revision when the histories forked once; the
/// merge of those when there are several). On a passage both sides changed differently, the side
/// whose authorship is the later ([ocptCompareRevisionAuthorship], read through
/// [OcptRevisionGraph.authorOf]: a revision that changed nothing is no authorship) is kept and the other is
/// returned as an [OcptFrontierConflict]; with no common ancestor at all the whole text of the
/// later side is kept. The two sides are put in a fixed order (by id), so the result does not
/// depend on which of them the caller holds as its own.
OcptFrontierMerge? ocptMergeFrontier({
  required OcptRevisionGraph graph,
  required Iterable<String> frontier,
  required String? Function(String id) textOf,
}) {
  final leaves = frontier.toList()..sort();
  if (leaves.isEmpty) {
    return null;
  }

  final authors = <String, OcptRevisionNode>{};
  var mergedIds = <String>[leaves.first];
  var mergedText = textOf(leaves.first);
  var mergedAuthor = graph.authorOf(leaves.first, authors);
  if (mergedText == null || mergedAuthor == null) {
    return null;
  }

  final conflicts = <OcptFrontierConflict>[];
  for (final leafId in leaves.skip(1)) {
    final leafText = textOf(leafId);
    final leafNode = graph.authorOf(leafId, authors);
    if (leafText == null || leafNode == null) {
      return null;
    }

    final accumulatedKey = mergedIds.join(',');
    final isMergedLeft = accumulatedKey.compareTo(leafId) < 0;
    final leftText = isMergedLeft ? mergedText! : leafText;
    final rightText = isMergedLeft ? leafText : mergedText!;
    final isMergedWinner = ocptCompareRevisionAuthorship(mergedAuthor!, leafNode) > 0;
    final isLeftWinner = isMergedLeft == isMergedWinner;
    final winner = isMergedWinner ? mergedAuthor : leafNode;
    final loser = isMergedWinner ? leafNode : mergedAuthor;

    final baseIds = graph.maximalCommonAncestors(mergedIds, [leafId]);
    final baseText = baseIds.isEmpty
        ? null
        : baseIds.length == 1
        ? textOf(baseIds.single)
        : ocptMergeFrontier(graph: graph, frontier: baseIds, textOf: textOf)?.text;

    // A common ancestor that exists but cannot be rebuilt is not an absence of ancestor: the merge
    // waits for it, instead of setting a whole text aside.
    if (baseIds.isNotEmpty && baseText == null) {
      return null;
    }

    if (baseText == null) {
      final winnerText = isLeftWinner ? leftText : rightText;
      final loserText = isLeftWinner ? rightText : leftText;
      if (loserText.trim().isNotEmpty && loserText != winnerText) {
        conflicts.add(
          OcptFrontierConflict(
            id: ocptFullTextConflictId(mergedIds: mergedIds, leafId: leafId),
            isFullText: true,
            leafId: leafId,
            stepId: ocptMergeStepId(mergedIds: mergedIds, leafId: leafId),
            startLine: 0,
            baseText: '',
            winnerText: '',
            loserText: loserText,
            contextBefore: '',
            contextAfter: '',
            winner: winner,
            loser: loser,
          ),
        );
      }
      mergedText = winnerText;
    } else {
      switch (ocptThreeWayMerge(base: baseText, left: leftText, right: rightText)) {
        case OcptCleanThreeWayMerge(mergedText: final clean):
          mergedText = clean;
        case final OcptThreeWayMergeConflict conflict:
          final resolved = conflict.resolve(leftWins: isLeftWinner);
          mergedText = resolved.text;
          final common = graph.ancestorsOfAll(baseIds);
          final mergedSide = graph.ancestorsOfAll(mergedIds).difference(common);
          final leafSide = graph.ancestorsOf(leafId).difference(common);
          for (var i = 0; i < resolved.hunks.length; i++) {
            final hunk = resolved.hunks[i];
            conflicts.add(
              OcptFrontierConflict(
                id: ocptHunkConflictId(mergedIds: mergedIds, leafId: leafId, hunkIndex: i),
                isFullText: false,
                leafId: leafId,
                stepId: ocptMergeStepId(mergedIds: mergedIds, leafId: leafId),
                startLine: hunk.startLine,
                baseText: hunk.hunk.baseLines.join('\n'),
                winnerText: (isLeftWinner ? hunk.hunk.leftLines : hunk.hunk.rightLines).join('\n'),
                loserText: (isLeftWinner ? hunk.hunk.rightLines : hunk.hunk.leftLines).join('\n'),
                contextBefore: hunk.contextBefore.join('\n'),
                contextAfter: hunk.contextAfter.join('\n'),
                winner: winner,
                loser: loser,
                winnerSide: isMergedWinner ? mergedSide : leafSide,
                loserSide: isMergedWinner ? leafSide : mergedSide,
              ),
            );
          }
      }
    }

    mergedIds = [...mergedIds, leafId];
    mergedAuthor = winner;
  }

  return OcptFrontierMerge(text: mergedText!, conflicts: conflicts);
}
