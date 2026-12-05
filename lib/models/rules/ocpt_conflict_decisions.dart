// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';

/// One decision about a conflict, as `sync_conflict_decisions` stores it: an immutable fact, never
/// updated, which every replica ends up holding.
class OcptConflictDecision extends Equatable {
  /// The id of the decision.
  final String id;

  /// The id of the conflict the decision is about.
  final String conflictId;

  /// What was decided.
  final OcptConflictChoice choice;

  /// The passage the decision leaves in the text.
  final String outcomeText;

  /// The digest of the outcome: two decisions with the same digest agree, whichever way they got
  /// there.
  final String outcomeDigest;

  /// The passage the decision took out of the text.
  final String discardedText;

  /// The device that decided.
  final String deviceId;

  /// When it was decided, in milliseconds since the epoch (UTC).
  final int decidedAtMs;

  /// The revision of the text that the decision sealed, or the empty string when the project does
  /// not share its text.
  final String revisionId;

  /// The ids of every decision that stood for the conflict when this one was made, and of those
  /// they replaced in turn: a decision knowing of another replaces it, whatever order they arrive
  /// in.
  final List<String> replacedIds;

  /// The device that stamped the write the decision made to a column or a tombstone, or the empty
  /// string when it wrote nothing but itself.
  final String writeDeviceId;

  /// The version that write was stamped with, or 0 when the decision made none.
  final int writeVersion;

  /// Get when the decision was made.
  DateTime get decidedAt => DateTime.fromMillisecondsSinceEpoch(decidedAtMs, isUtc: true);

  /// Class constructor
  const OcptConflictDecision({
    required this.id,
    required this.conflictId,
    required this.choice,
    required this.outcomeText,
    required this.outcomeDigest,
    required this.discardedText,
    required this.deviceId,
    required this.decidedAtMs,
    required this.revisionId,
    required this.replacedIds,
    this.writeDeviceId = '',
    this.writeVersion = 0,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    conflictId,
    choice,
    outcomeText,
    outcomeDigest,
    discardedText,
    deviceId,
    decidedAtMs,
    revisionId,
    replacedIds,
    writeDeviceId,
    writeVersion,
  ];
}

/// Where a conflict stands once every decision about it is known.
enum OcptConflictPhase {
  /// Nobody decided.
  open,

  /// The decisions that stand agree on the outcome.
  resolved,

  /// Decisions made without knowing one another disagree: the conflict is open again.
  reopened,
}

/// What a set of decisions says of a conflict: a function of the set alone, so the replicas that
/// hold the same decisions agree whatever order they received them in.
class OcptConflictVerdict {
  /// Where the conflict stands.
  final OcptConflictPhase phase;

  /// The decisions no other decision replaces, by id.
  final List<OcptConflictDecision> standing;

  /// The distinct outcomes of [standing], the one found in the text first, then the others by
  /// digest; one when [phase] is resolved, none when it is open.
  final List<OcptConflictDecision> candidates;

  /// The candidate whose outcome is found in the text, or null when none is (a passage deleted or
  /// rewritten since, or a text the decisions combined): nothing is then "in the text".
  final OcptConflictDecision? located;

  /// Tell whether the conflict waits for a decision.
  bool get isOpen => phase != OcptConflictPhase.resolved;

  /// Class constructor
  const OcptConflictVerdict({
    required this.phase,
    required this.standing,
    required this.candidates,
    required this.located,
  });
}

/// Get the verdict of [decisions], all of them about one conflict (or one card of several rows).
///
/// A decision replaces every id in its `replacedIds`; the ones no decision replaces stand. None
/// standing is an open conflict, standing decisions that agree a resolved one, and standing
/// decisions that disagree a reopened one, whose candidates are the distinct outcomes. [isInText],
/// when given, tells whether an outcome is found in the script (by location, never by substring:
/// an empty outcome is found nowhere); the one that is comes first among the candidates and is
/// [OcptConflictVerdict.located]. Without it the first candidate counts as located.
OcptConflictVerdict ocptConflictVerdict(
  Iterable<OcptConflictDecision> decisions, {
  bool Function(OcptConflictDecision outcome)? isInText,
}) {
  final all = decisions.toList();
  final replaced = {for (final decision in all) ...decision.replacedIds};
  final standing = [
    for (final decision in all)
      if (!replaced.contains(decision.id)) decision,
  ]..sort((a, b) => a.id.compareTo(b.id));

  final byDigest = <String, OcptConflictDecision>{};
  for (final decision in standing) {
    byDigest.putIfAbsent(decision.outcomeDigest, () => decision);
  }
  final candidates = byDigest.values.toList()
    ..sort((a, b) {
      final aInText = isInText != null && isInText(a) ? 0 : 1;
      final bInText = isInText != null && isInText(b) ? 0 : 1;

      return aInText != bInText ? aInText - bInText : a.outcomeDigest.compareTo(b.outcomeDigest);
    });

  return OcptConflictVerdict(
    phase: standing.isEmpty
        ? OcptConflictPhase.open
        : candidates.length == 1
        ? OcptConflictPhase.resolved
        : OcptConflictPhase.reopened,
    standing: standing,
    candidates: candidates,
    located: candidates.isEmpty
        ? null
        : isInText == null || isInText(candidates.first)
        ? candidates.first
        : null,
  );
}

/// Get the ids a new decision about the conflict whose decisions are [known] replaces: every one
/// of them that stands, and everything those replaced.
List<String> ocptReplacedIdsFor(Iterable<OcptConflictDecision> known) {
  final all = known.toList();

  return ({for (final decision in all) decision.id, for (final d in all) ...d.replacedIds}.toList()
    ..sort());
}
