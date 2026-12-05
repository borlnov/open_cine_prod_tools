// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

/// How long a conflict stays shown once it was decided.
const ocptResolvedConflictRetention = Duration(days: 30);

/// Group the live conflict [rows] into the cards the people concerned see, in the order of the
/// script: the episodes in [screenplayOrder], then the place of the passage in its text.
///
/// Rows are one card only when they are about the same lost passage: the same device and version
/// lost it, the lost text and the text it replaced are the same, and one side of their context
/// is the same, whichever revision the merge that raised them ended on: a later merge over
/// another set of revisions repeats the passage it set aside. Two rows of one merge step are
/// never one card, however alike: they are two passages. The row standing for the card is the
/// one whose kept passage is found in the text, the earliest detected otherwise. A card is open
/// while the decisions about it, [decisions], leave it open or reopened; a card decided more
/// than [ocptResolvedConflictRetention] before [now] is left out. [screenplayTexts] gives the
/// current text of each screenplay by id, to tell whether the passage that stayed can still be
/// found ([OcptConflictGroup.canTakeOther]) and to put the candidate that is in the text first.
List<OcptConflictGroup> ocptGroupConflicts({
  required Iterable<OcptSyncConflictRow> rows,
  required Iterable<OcptConflictDecision> decisions,
  required Map<String, String> screenplayTexts,
  required DateTime now,
  Map<String, List<OcptSceneRow>> scenes = const {},
  Map<String, int> screenplayOrder = const {},
  Map<String, String> episodeNames = const {},
}) {
  final clusters = <List<OcptSyncConflictRow>>[];
  final sorted = rows.where((row) => !row.isDeleted).toList()..sort((a, b) => a.id.compareTo(b.id));
  for (final row in sorted) {
    final cluster = clusters.where((members) => _belongsTo(row, members)).firstOrNull;
    if (cluster == null) {
      clusters.add([row]);
    } else {
      cluster.add(row);
    }
  }

  final limit = now.toUtc().subtract(ocptResolvedConflictRetention).millisecondsSinceEpoch;
  final groups = <OcptConflictGroup>[];
  for (final members in clusters) {
    final text = screenplayTexts[members.first.screenplayId];
    final head = _headOf(members, text);
    final ids = {for (final member in members) member.id};
    final cardDecisions = [
      for (final decision in decisions)
        if (ids.contains(decision.conflictId)) decision,
    ];
    final isFull = head.kind == OcptSyncConflictKind.screenplayFullText;
    // "In the text" is a matter of location, never of substring: a passage deleted since is found
    // nowhere, and an empty whole text is no text at all.
    bool isInText(OcptConflictDecision outcome) =>
        text != null &&
        (isFull
            ? outcome.outcomeText.isNotEmpty && outcome.outcomeText == text
            : _locate(members, text, outcome.outcomeText) != null);
    final verdict = ocptConflictVerdict(cardDecisions, isInText: isInText);
    final lastDecided = cardDecisions.isEmpty
        ? 0
        : cardDecisions.map((d) => d.decidedAtMs).reduce((a, b) => a > b ? a : b);
    if (!verdict.isOpen && lastDecided < limit) {
      continue;
    }

    final present = verdict.phase == OcptConflictPhase.open
        ? head.winnerText
        : (verdict.located ?? verdict.candidates.first).outcomeText;
    final located = text == null || isFull ? null : _locate(members, text, present);
    final gap = text == null || isFull || located != null ? null : _gapOf(members, text);
    final scene = head.kind == OcptSyncConflictKind.screenplayHunk && located != null
        ? _sceneAt(located.line, text!, scenes[head.screenplayId] ?? const [])
        : null;

    groups.add(
      OcptConflictGroup(
        rowIds: [for (final member in members) member.id],
        kind: head.kind,
        targetTableName: head.targetTableName,
        rowId: head.rowId,
        columnName: head.columnName,
        screenplayId: head.screenplayId,
        startLine: located?.line ?? head.startLine,
        baseText: head.baseText,
        winnerText: head.winnerText,
        loserText: head.loserText,
        contextBefore: head.contextBefore,
        contextAfter: head.contextAfter,
        winnerDeviceId: head.winnerDeviceId,
        loserDeviceId: head.loserDeviceId,
        detectedAt: head.detectedAt,
        decisions: cardDecisions,
        verdict: verdict,
        episodeName: episodeNames[head.screenplayId],
        gapText: gap,
        canTakeOther: verdict.phase == OcptConflictPhase.open
            ? isFull || located != null
            : verdict.located != null,
        mode: ocptConflictModeOfTable(head.targetTableName),
        sceneId: scene?.id ?? '',
        sceneNumber: scene == null ? 0 : scene.position + 1,
        sceneHeading: scene?.heading ?? '',
      ),
    );
  }

  groups.sort((a, b) {
    final byEpisode = (screenplayOrder[a.screenplayId] ?? 0).compareTo(
      screenplayOrder[b.screenplayId] ?? 0,
    );
    if (byEpisode != 0) {
      return byEpisode;
    }
    final byPlace = a.startLine.compareTo(b.startLine);

    return byPlace != 0 ? byPlace : a.id.compareTo(b.id);
  });

  return groups;
}

/// Tell whether [row] is about the same lost passage as every one of [members].
bool _belongsTo(OcptSyncConflictRow row, List<OcptSyncConflictRow> members) {
  final first = members.first;
  if (row.kind != first.kind ||
      row.targetTableName != first.targetTableName ||
      row.rowId != first.rowId ||
      row.columnName != first.columnName) {
    return false;
  }

  return members.every(
    (member) =>
        member.stepId != row.stepId &&
        member.loserDeviceId == row.loserDeviceId &&
        member.loserVersion == row.loserVersion &&
        member.loserText == row.loserText &&
        member.baseText == row.baseText &&
        (row.kind == OcptSyncConflictKind.screenplayFullText ||
            member.contextBefore == row.contextBefore ||
            member.contextAfter == row.contextAfter),
  );
}

/// Pick the row of [members] that stands for the card: the earliest detected whose kept passage is
/// found in [text], the earliest detected when none is (or when [text] is not known).
OcptSyncConflictRow _headOf(List<OcptSyncConflictRow> members, String? text) {
  final byAge = [...members]
    ..sort((a, b) {
      final byTime = a.detectedAt.compareTo(b.detectedAt);

      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  if (text == null || byAge.first.kind != OcptSyncConflictKind.screenplayHunk) {
    return byAge.first;
  }

  return byAge.where((row) => _locate([row], text, row.winnerText) != null).firstOrNull ??
      byAge.first;
}

/// Find where the passage [present] of the card [members] stands in [text]: the line it starts on.
({int line, int length})? _locate(List<OcptSyncConflictRow> members, String text, String present) {
  for (final member in members) {
    final span = ocptLocatePassage(
      text: text,
      passage: present,
      contextBefore: member.contextBefore,
      contextAfter: member.contextAfter,
      hintLine: member.startLine,
    );
    if (span != null) {
      return (line: span.start, length: span.length);
    }
  }

  return null;
}

/// Get the text standing where the passage of the card [members] was in [text], found by the lines
/// around it, or null when the place cannot be found.
String? _gapOf(List<OcptSyncConflictRow> members, String text) {
  for (final member in members) {
    final span = ocptLocateGap(
      text: text,
      contextBefore: member.contextBefore,
      contextAfter: member.contextAfter,
      hintLine: member.startLine,
    );
    if (span != null) {
      return text.split('\n').skip(span.start).take(span.length).join('\n');
    }
  }

  return null;
}

/// Find the scene of [scenes] the line [line] of [text] is in, or null before the first heading.
OcptSceneRow? _sceneAt(int line, String text, List<OcptSceneRow> scenes) {
  final lines = text.split('\n');
  var offset = 0;
  for (var i = 0; i < line && i < lines.length; i++) {
    offset += lines[i].length + 1;
  }

  OcptSceneRow? found;
  for (final scene in scenes) {
    if (!scene.isDeleted &&
        scene.charStart <= offset &&
        (found == null || scene.charStart > found.charStart)) {
      found = scene;
    }
  }

  return found;
}
