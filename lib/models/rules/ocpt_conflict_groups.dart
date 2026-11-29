// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_resolution_record.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_status.dart';

/// Group the live conflict [rows] into the cards the people concerned see, oldest detection first.
///
/// Rows about the same lost passage — the same kind, the same target and the same version set
/// aside — are one card, and a decision is written to every one of them. A card is open while one
/// of its rows is; its record is the latest decision any of them holds. [screenplayTexts] gives
/// the current text of each screenplay by id, to tell whether the passage that stayed can still be
/// found ([OcptConflictGroup.canTakeOther]).
///
/// [scenes] gives the live scenes of each screenplay by id (any order), to name the one a passage
/// is in.
List<OcptConflictGroup> ocptGroupConflicts({
  required Iterable<OcptSyncConflictRow> rows,
  required Map<String, String> screenplayTexts,
  Map<String, List<OcptSceneRow>> scenes = const {},
}) {
  final byKey = <String, List<OcptSyncConflictRow>>{};
  for (final row in rows) {
    if (row.isDeleted) {
      continue;
    }

    final key = [
      row.kind.name,
      row.targetTableName,
      row.rowId,
      row.columnName,
      row.loserText,
    ].join('\u0000');
    byKey.putIfAbsent(key, () => []).add(row);
  }

  final groups = <OcptConflictGroup>[];
  for (final members in byKey.values) {
    members.sort((a, b) => a.id.compareTo(b.id));
    final head = members.reduce((a, b) => b.detectedAt.isBefore(a.detectedAt) ? b : a);

    final records = [
      for (final member in members) OcptConflictResolutionRecord.tryParse(member.resolutionRecord),
    ].nonNulls.toList()..sort((a, b) => a.resolvedAtMs.compareTo(b.resolvedAtMs));
    final isOpen = members.any(
      (member) =>
          member.status == OcptSyncConflictStatus.open &&
          !(OcptConflictResolutionRecord.tryParse(member.resolutionRecord)?.isResolved ?? false),
    );
    final text = screenplayTexts[head.screenplayId];
    final scene = head.kind == OcptSyncConflictKind.screenplayHunk && text != null
        ? _sceneOf(head, text, scenes[head.screenplayId] ?? const [])
        : null;

    groups.add(
      OcptConflictGroup(
        rowIds: [for (final member in members) member.id],
        kind: head.kind,
        targetTableName: head.targetTableName,
        rowId: head.rowId,
        columnName: head.columnName,
        screenplayId: head.screenplayId,
        startLine: head.startLine,
        baseText: head.baseText,
        winnerText: head.winnerText,
        loserText: head.loserText,
        contextBefore: head.contextBefore,
        contextAfter: head.contextAfter,
        winnerDeviceId: head.winnerDeviceId,
        loserDeviceId: head.loserDeviceId,
        detectedAt: head.detectedAt,
        record: records.isEmpty ? null : records.last,
        isOpen: isOpen,
        canTakeOther: _canTakeOther(members, text),
        mode: ocptConflictModeOfTable(head.targetTableName),
        sceneId: scene?.id ?? '',
        sceneNumber: scene == null ? 0 : scene.position + 1,
        sceneHeading: scene?.heading ?? '',
      ),
    );
  }

  groups.sort((a, b) {
    final byDate = a.detectedAt.compareTo(b.detectedAt);

    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  });

  return groups;
}

/// Tell whether the version set aside can be put back: for a whole text always, for a passage
/// when one row of [members] finds the passage that stayed in [text].
bool _canTakeOther(List<OcptSyncConflictRow> members, String? text) {
  if (members.first.kind == OcptSyncConflictKind.screenplayFullText) {
    return true;
  }
  if (text == null) {
    return false;
  }

  return members.any(
    (member) =>
        ocptLocatePassage(
          text: text,
          passage: member.winnerText,
          contextBefore: member.contextBefore,
          contextAfter: member.contextAfter,
          hintLine: member.startLine,
        ) !=
        null,
  );
}

/// Find the scene of [scenes] the passage of [row] is in, or null when it comes before the first
/// heading: the passage is looked up in [text], the recorded line being the hint.
OcptSceneRow? _sceneOf(OcptSyncConflictRow row, String text, List<OcptSceneRow> scenes) {
  final span = ocptLocatePassage(
    text: text,
    passage: row.winnerText,
    contextBefore: row.contextBefore,
    contextAfter: row.contextAfter,
    hintLine: row.startLine,
  );
  final line = span?.start ?? row.startLine;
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
