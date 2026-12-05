// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_frontier_merge.dart';

/// One decision as a merge reads it: which conflict it is about, the revision it sealed and the
/// passage it left in the text.
typedef OcptSealedDecision = ({String conflictId, String revisionId, String outcomeText});

/// The decisions taken about the conflicts of a screenplay, with the revision each sealed: what
/// says whether the two sides of a merge disagree about one conflict, as two people who decided
/// it apart do.
///
/// Recording a row for such a disagreement would only be a conflict about a conflict: the two
/// decisions, which stand side by side, reopen the conflict they are about.
///
/// A pure function of the revisions and of the decision rows, which travel in the same changeset
/// as the revision they sealed and are applied with it, before any text is merged. A replica that
/// holds the revisions without a decision (a changeset applied in part) would record a row the
/// others do not; the text it merges is the same either way, since the choice of the side that
/// stays reads the revisions alone, and a row once written is never taken back, so the worst
/// outcome is one more row, which the grouping of the cards folds into the conflict it repeats.
class OcptDecidedConflicts {
  /// The decisions, those whose revision is known.
  final List<OcptSealedDecision> decisions;

  /// Class constructor
  const OcptDecidedConflicts(this.decisions);

  /// Tell whether [conflict] is a conflict about decisions.
  ///
  /// It is when **each** side of the step, the revisions of its own that the other does not reach
  /// (so a decision both already knew is neither side's), holds the revision of a decision about
  /// the **same** conflict, and the passage each side kept or set aside is a contiguous run of the
  /// lines that decision left in the text: a hunk only covers the lines the two sides differ on,
  /// not the whole passage they decided. Two unrelated decisions, or an earlier one that both sides
  /// share, never hide a conflict whose texts merely happen to equal their outcomes.
  bool isAbout(OcptFrontierConflict conflict) {
    if (conflict.isFullText) {
      return false;
    }

    final keptOn = _outcomesOf(conflict.winnerSide, conflict.winnerText, conflict.baseText);
    final setAsideOn = _outcomesOf(conflict.loserSide, conflict.loserText, conflict.baseText);

    return keptOn.intersection(setAsideOn).isNotEmpty;
  }

  /// Get the ids of the conflicts a decision sealed in [side] is about, and whose outcome holds
  /// [hunkText] as a run of lines. [baseText] is the passage the hunk replaced.
  Set<String> _outcomesOf(Set<String> side, String hunkText, String baseText) => {
    for (final decision in decisions)
      if (side.contains(decision.revisionId) &&
          _isRunOf(hunk: hunkText, outcome: decision.outcomeText, isDeletion: baseText.isNotEmpty))
        decision.conflictId,
  };

  /// Tell whether the lines of [hunk] are a contiguous run of the lines of [outcome]. An empty hunk
  /// is a run of an empty outcome, of an outcome with a blank line, and, when [isDeletion] (the
  /// hunk replaced lines of the passage), of any outcome: the side deleted lines of the passage.
  static bool _isRunOf({required String hunk, required String outcome, required bool isDeletion}) {
    final outcomeLines = outcome.split('\n');
    if (hunk.isEmpty) {
      return isDeletion || outcomeLines.contains('');
    }

    final hunkLines = hunk.split('\n');
    for (var start = 0; start + hunkLines.length <= outcomeLines.length; start++) {
      var isMatch = true;
      for (var i = 0; i < hunkLines.length && isMatch; i++) {
        isMatch = outcomeLines[start + i] == hunkLines[i];
      }
      if (isMatch) {
        return true;
      }
    }

    return false;
  }
}
