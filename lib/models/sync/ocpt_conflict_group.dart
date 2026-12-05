// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// What the people concerned see of a conflict: one card, built from every `sync_conflicts` row
/// about the same lost passage (a step of the merge that a later leaf superseded can leave a
/// second row for the passage a later step repeats), resolved together.
class OcptConflictGroup extends Equatable {
  /// The ids of every row of the card, in id order: what one resolution is written to.
  final List<String> rowIds;

  /// What kind of disagreement the card is about.
  final OcptSyncConflictKind kind;

  /// The SQL name of the table of the row the conflict is about.
  final String targetTableName;

  /// The id of the row the conflict is about.
  final String rowId;

  /// The column the conflict is about, or the empty string for a passage of a text.
  final String columnName;

  /// The screenplay the conflict is about, or the empty string.
  final String screenplayId;

  /// The index of the first line of the kept passage when the conflict was detected: a hint.
  final int startLine;

  /// The passage as the common ancestor held it.
  final String baseText;

  /// The passage that stays in the text.
  final String winnerText;

  /// The passage that was set aside.
  final String loserText;

  /// The lines before the kept passage.
  final String contextBefore;

  /// The lines after the kept passage.
  final String contextAfter;

  /// The device whose version stayed.
  final String winnerDeviceId;

  /// The device whose version was set aside.
  final String loserDeviceId;

  /// When the conflict was detected.
  final DateTime detectedAt;

  /// Every decision about the card, whichever way it ended.
  final List<OcptConflictDecision> decisions;

  /// Where the card stands, derived from [decisions].
  final OcptConflictVerdict verdict;

  /// The name of the episode the passage is in, or null when the project has a single one.
  final String? episodeName;

  /// Tell whether the passage that stayed can be found in the text now, which "take the other"
  /// needs to know where to put the version set aside.
  final bool canTakeOther;

  /// The passage standing where the card's passage was, when none of the versions of the card is
  /// found in the text (it was rewritten since) but the lines around it still are: what an edit of
  /// the card starts from and replaces. Null when a version is found, or the place is not.
  final String? gapText;

  /// Get the production mode the conflict is shown in, or null when it has none.
  final OcptWorkspaceMode? mode;

  /// The id of the scene the passage is in, or the empty string when it is before the first scene
  /// heading or the card is not about a passage.
  final String sceneId;

  /// The number of that scene, counted from one, or 0 for none.
  final int sceneNumber;

  /// The heading of that scene, or the empty string.
  final String sceneHeading;

  /// Tell whether the card still waits for a decision.
  bool get isOpen => verdict.isOpen;

  /// Get the passage that is in the text now: the version that stayed, or, once decisions
  /// disagreed, the candidate found in the text, or the first candidate when none is.
  String get currentText => verdict.phase == OcptConflictPhase.open
      ? winnerText
      : (verdict.located ?? verdict.candidates.first).outcomeText;

  /// Get the passage "take the other" would put in the text: the version set aside, or, once
  /// decisions disagreed, the first candidate that is not the one in the text.
  String get otherText => verdict.phase == OcptConflictPhase.open
      ? loserText
      : (others.firstOrNull ?? verdict.candidates.first).outcomeText;

  /// Get the candidates a decision could put in the text instead of the one that is there, once
  /// decisions disagreed; none for a conflict nobody decided.
  List<OcptConflictDecision> get others => verdict.phase == OcptConflictPhase.reopened
      ? [
          for (final candidate in verdict.candidates)
            if (candidate != verdict.located) candidate,
        ]
      : const [];

  /// Tell whether the card says which version is in the text: false once decisions disagreed and
  /// none of the candidates is found in it, where nothing is "kept" and "keep" has nothing to keep.
  bool get isPresentKnown => verdict.phase != OcptConflictPhase.reopened || verdict.located != null;

  /// Get the decision that settled the card (the one that stands, or the latest), or null while
  /// nobody decided.
  OcptConflictDecision? get lastDecision {
    final pool = verdict.standing.isNotEmpty ? verdict.standing : decisions;
    if (pool.isEmpty) {
      return null;
    }

    return pool.reduce((a, b) => b.decidedAtMs > a.decidedAtMs ? b : a);
  }

  /// Tell whether the card is about a whole text rather than a passage.
  bool get isFullText => kind == OcptSyncConflictKind.screenplayFullText;

  /// Get the card identified by its first row.
  String get id => rowIds.first;

  /// Class constructor
  const OcptConflictGroup({
    required this.rowIds,
    required this.kind,
    required this.targetTableName,
    required this.rowId,
    required this.columnName,
    required this.screenplayId,
    required this.startLine,
    required this.baseText,
    required this.winnerText,
    required this.loserText,
    required this.contextBefore,
    required this.contextAfter,
    required this.winnerDeviceId,
    required this.loserDeviceId,
    required this.detectedAt,
    required this.decisions,
    required this.verdict,
    this.episodeName,
    this.gapText,
    required this.canTakeOther,
    required this.mode,
    this.sceneId = '',
    this.sceneNumber = 0,
    this.sceneHeading = '',
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    rowIds,
    kind,
    targetTableName,
    rowId,
    columnName,
    screenplayId,
    startLine,
    baseText,
    winnerText,
    loserText,
    contextBefore,
    contextAfter,
    winnerDeviceId,
    loserDeviceId,
    detectedAt,
    decisions,
    verdict.phase,
    episodeName,
    gapText,
    canTakeOther,
    mode,
    sceneId,
    sceneNumber,
    sceneHeading,
  ];
}
