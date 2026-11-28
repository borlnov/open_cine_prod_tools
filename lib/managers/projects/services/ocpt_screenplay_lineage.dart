// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_frontier_merge.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_line_delta.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_graph.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_status.dart';

/// The reads and writes of a screenplay's text lineage — its revisions, the head each replica holds
/// and the conflicts a merge sets aside — over a database whose transaction and
/// [OcptRowStampService] belong to the caller.
///
/// A revision is **sealed** from the working text (`screenplays.fountainText`) when it differs from
/// the head, so the lineage records an edit only once a replica shares its text
/// (`OcptScreenplayMergeService.sealAll`, at every push) or must merge it. The functions here know
/// nothing of when that happens; `OcptScreenplayMergeService` decides it for the sync engine, and
/// `OcptScreenplayService` for an editor buffer older than the stored text. Every method must run
/// inside the caller's transaction, and its stamps are flushed by the caller, once.
class OcptScreenplayLineage {
  /// The version every root revision carries: a root is identified by the digest of its text, so
  /// its row must be the very same on every replica, authorship included.
  static const rootAuthorVersion = 0;

  /// The device every root revision names: none, for the reason [rootAuthorVersion] gives.
  static const rootAuthorDeviceId = '';

  /// The creation time every root revision carries, for the reason [rootAuthorVersion] gives.
  static final rootCreatedAt = DateTime.utc(2000);

  /// Class constructor
  const OcptScreenplayLineage._();

  /// Read the ids [joined] (as a head or a revision stores them) as a list.
  static List<String> splitIds(String? joined) =>
      joined == null || joined.isEmpty ? const [] : joined.split(',');

  /// Write [ids] as a head or a revision stores them: sorted, joined with commas.
  static String joinIds(Iterable<String> ids) => (ids.toList()..sort()).join(',');

  /// Get the head the replica holds for the screenplay [screenplayId], or null when its text has
  /// not started to be shared.
  static Future<OcptScreenplaySyncHeadRow?> loadHead({
    required OcptProjectDatabase database,
    required String screenplayId,
  }) => (database.select(
    database.ocptScreenplaySyncHeadsTable,
  )..where((table) => table.screenplayId.equals(screenplayId))).getSingleOrNull();

  /// Move the head of the screenplay [screenplayId] to the leaves [revisionIds], whose merged text
  /// is [text].
  static Future<void> saveHead({
    required OcptProjectDatabase database,
    required String screenplayId,
    required Iterable<String> revisionIds,
    required String text,
  }) => database
      .into(database.ocptScreenplaySyncHeadsTable)
      .insertOnConflictUpdate(
        OcptScreenplaySyncHeadsTableCompanion.insert(
          screenplayId: screenplayId,
          headRevisionIds: joinIds(revisionIds),
          headText: text,
        ),
      );

  /// Load every live revision of the screenplay [screenplayId], by id.
  static Future<Map<String, OcptScreenplayRevisionRow>> loadRevisions({
    required OcptProjectDatabase database,
    required String screenplayId,
  }) async {
    final rows = await (database.select(
      database.ocptScreenplayRevisionsTable,
    )..where((table) => table.screenplayId.equals(screenplayId) & table.isDeleted.not())).get();

    return {for (final row in rows) row.id: row};
  }

  /// Get the graph of [revisions].
  static OcptRevisionGraph graphOf(Map<String, OcptScreenplayRevisionRow> revisions) =>
      OcptRevisionGraph(revisions.values.map(nodeOf));

  /// Get the node a graph reads out of [row].
  static OcptRevisionNode nodeOf(OcptScreenplayRevisionRow row) => OcptRevisionNode(
    id: row.id,
    parentId: row.parentId,
    mergedParentIds: splitIds(row.mergedParentIds),
    authorVersion: row.authorVersion,
    authorDeviceId: row.authorDeviceId,
  );

  /// Seal the working text [workingText] of the screenplay [screenplayId] into the lineage, and
  /// answer the head that results, or null when there is nothing to record yet: no head and a
  /// blank text, which a revision another replica made adopts instead of colliding with.
  ///
  /// - A replica with no head records its text as a **root**, of an id derived from the digest of
  ///   the text: two replicas that hold the same text on the day they start sharing derive the same
  ///   root.
  /// - A text that differs from the head is recorded as a revision written over the leaves of the
  ///   head, authored by [stamps]' device at its tick.
  /// - A text equal to the head's changes nothing.
  static Future<OcptScreenplaySyncHeadRow?> seal({
    required OcptProjectDatabase database,
    required String screenplayId,
    required String workingText,
    required OcptRowStampService stamps,
    required String deviceId,
  }) async {
    final head = await loadHead(database: database, screenplayId: screenplayId);

    if (head == null) {
      if (workingText.isEmpty) {
        return null;
      }

      final digest = ocptTextDigest(workingText);
      final rootId = ocptRootRevisionId(screenplayId: screenplayId, textDigest: digest);
      await _writeRevision(
        database: database,
        stamps: stamps,
        row: OcptScreenplayRevisionRow(
          id: rootId,
          screenplayId: screenplayId,
          delta: workingText,
          textDigest: digest,
          authorVersion: rootAuthorVersion,
          authorDeviceId: rootAuthorDeviceId,
          createdAt: rootCreatedAt,
          isDeleted: false,
        ),
      );
      await saveHead(
        database: database,
        screenplayId: screenplayId,
        revisionIds: [rootId],
        text: workingText,
      );

      return loadHead(database: database, screenplayId: screenplayId);
    }

    if (head.headText == workingText) {
      return head;
    }

    final id = ocptSealedRevisionId();
    final parents = splitIds(head.headRevisionIds);
    await _writeRevision(
      database: database,
      stamps: stamps,
      row: OcptScreenplayRevisionRow(
        id: id,
        screenplayId: screenplayId,
        parentId: parents.first,
        mergedParentIds: parents.length > 1 ? joinIds(parents.skip(1)) : null,
        delta: ocptComputeLineDelta(head.headText, workingText).encode(),
        textDigest: ocptTextDigest(workingText),
        authorVersion: stamps.version,
        authorDeviceId: deviceId,
        createdAt: DateTime.now(),
        isDeleted: false,
      ),
    );
    await saveHead(
      database: database,
      screenplayId: screenplayId,
      revisionIds: [id],
      text: workingText,
    );

    return loadHead(database: database, screenplayId: screenplayId);
  }

  /// Write the conflict [row] unless a row already holds its id: a conflict once recorded is never
  /// written over, so a resolution made since stays what it is when a later merge recomputes the
  /// step that raised it.
  static Future<void> writeConflict({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptSyncConflictRow row,
  }) async {
    final current = await (database.select(
      database.ocptSyncConflictsTable,
    )..where((table) => table.id.equals(row.id))).getSingleOrNull();
    if (current != null) {
      return;
    }

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptSyncConflictsTable,
      rowId: row.id,
      current: null,
      next: row,
      stamps: stamps,
    );
  }

  /// Build the row recording [conflict], a passage (or a whole text) of the screenplay
  /// [screenplayId] a merge set aside, detected at [detectedAt].
  ///
  /// Every column derives from the merge, so the replicas that detect the conflict build the same
  /// row.
  static OcptSyncConflictRow conflictRow({
    required String screenplayId,
    required OcptFrontierConflict conflict,
    required DateTime detectedAt,
    String? id,
  }) => OcptSyncConflictRow(
    id: id ?? conflict.id,
    kind: conflict.isFullText
        ? OcptSyncConflictKind.screenplayFullText
        : OcptSyncConflictKind.screenplayHunk,
    targetTableName: 'screenplays',
    rowId: screenplayId,
    columnName: '',
    screenplayId: screenplayId,
    revisionId: conflict.leafId,
    startLine: conflict.startLine,
    baseText: conflict.baseText,
    winnerText: conflict.winnerText,
    loserText: conflict.loserText,
    contextBefore: conflict.contextBefore,
    contextAfter: conflict.contextAfter,
    winnerDeviceId: conflict.winner.authorDeviceId,
    winnerVersion: conflict.winner.authorVersion,
    loserDeviceId: conflict.loser.authorDeviceId,
    loserVersion: conflict.loser.authorVersion,
    detectedAt: detectedAt,
    status: OcptSyncConflictStatus.open,
    isDeleted: false,
  );

  /// Write [row], a revision, stamping what changed against the row already stored under its id.
  static Future<void> _writeRevision({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required OcptScreenplayRevisionRow row,
  }) async {
    final current = await (database.select(
      database.ocptScreenplayRevisionsTable,
    )..where((table) => table.id.equals(row.id))).getSingleOrNull();

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptScreenplayRevisionsTable,
      rowId: row.id,
      current: current,
      next: row,
      stamps: stamps,
    );
  }
}

/// Reconstruct the text of the revisions of one screenplay, and the text the leaves of its
/// history merge into.
///
/// The text of a revision is its delta applied to the text of what it was written over — its
/// parent, or the merge of its parents ([foldTextOf]) — and a root's is its delta. Starting from
/// the head, whose text the replica holds, every ancestor of a single-parent chain is first
/// recovered **backwards**, by the inverse of each delta, so a revision close to the head costs
/// a few deltas; otherwise the text is rebuilt forwards from the nearest text known. Every text
/// is checked against the digest its revision recorded, and one that does not match, or a chain
/// with a missing parent, answers null: the merge then leaves that revision out.
class OcptRevisionTexts {
  /// The graph of the revisions.
  final OcptRevisionGraph graph;

  /// The revisions of the screenplay, by id.
  final Map<String, OcptScreenplayRevisionRow> _rows;

  /// The texts found so far, by revision id.
  final Map<String, String> _known;

  /// The merged texts found so far, by the ids merged.
  final Map<String, String?> _folds;

  /// The revision whose text the head gives, when the head is a single revision.
  final String? _headId;

  /// Whether the chain above the head was already recovered.
  bool _isHeadWalked;

  /// Build the resolver of [rows], knowing that the leaves [headIds] merge into [headText].
  OcptRevisionTexts({
    required Map<String, OcptScreenplayRevisionRow> rows,
    required List<String> headIds,
    required String? headText,
  }) : _rows = rows,
       graph = OcptScreenplayLineage.graphOf(rows),
       _known = {if (headIds.length == 1 && headText != null) headIds.single: headText},
       _folds = {
         if (headIds.length > 1 && headText != null)
           OcptScreenplayLineage.joinIds(headIds): headText,
       },
       _headId = headIds.length == 1 ? headIds.single : null,
       _isHeadWalked = false;

  /// Get the row of the revision [id], or null when it is unknown.
  OcptScreenplayRevisionRow? rowOf(String id) => _rows[id];

  /// Get the text the leaves [ids] merge into, or null when one cannot be reconstructed.
  String? foldTextOf(Iterable<String> ids) {
    final key = OcptScreenplayLineage.joinIds(ids);
    if (_folds.containsKey(key)) {
      return _folds[key];
    }

    final merged = ids.length == 1
        ? textOf(ids.single)
        : ocptMergeFrontier(graph: graph, frontier: ids, textOf: textOf)?.text;
    _folds[key] = merged;

    return merged;
  }

  /// Get the text of the revision [id], or null when it cannot be reconstructed.
  String? textOf(String id) {
    final known = _known[id];
    if (known != null) {
      return known;
    }

    // Climb from [id] to a revision whose text is known, a root, or one written over several
    // parents, remembering the single-parent steps to walk back down.
    final steps = <OcptScreenplayRevisionRow>[];
    var currentId = id;
    String? text;
    while (text == null) {
      final cached = _known[currentId];
      if (cached != null) {
        text = cached;
        break;
      }

      if (!_isHeadWalked) {
        _walkHead();
        continue;
      }

      final row = _rows[currentId];
      if (row == null) {
        return null;
      }

      final parents = [
        if (row.parentId != null) row.parentId!,
        ...OcptScreenplayLineage.splitIds(row.mergedParentIds),
      ];
      if (parents.isEmpty) {
        if (ocptTextDigest(row.delta) != row.textDigest) {
          return null;
        }

        _known[row.id] = row.delta;
        text = row.delta;
      } else if (parents.length > 1) {
        final base = foldTextOf(parents);
        final next = base == null ? null : _apply(row.delta, base);
        if (next == null || ocptTextDigest(next) != row.textDigest) {
          return null;
        }

        _known[row.id] = next;
        text = next;
      } else {
        steps.add(row);
        currentId = parents.single;
      }
    }

    for (final row in steps.reversed) {
      final next = _apply(row.delta, text!);
      if (next == null || ocptTextDigest(next) != row.textDigest) {
        return null;
      }

      _known[row.id] = next;
      text = next;
    }

    return _known[id];
  }

  /// Recover the text of every ancestor of the head along its single-parent chain, undoing each
  /// delta in turn, until a root or a revision written over several parents.
  void _walkHead() {
    _isHeadWalked = true;
    var currentId = _headId;
    while (currentId != null) {
      final row = _rows[currentId];
      final text = _known[currentId];
      if (row == null || text == null || row.parentId == null) {
        return;
      }
      if (row.mergedParentIds != null) {
        return;
      }

      final parent = _rows[row.parentId!];
      if (parent == null) {
        return;
      }

      final previous = _undo(row.delta, text);
      if (previous == null || ocptTextDigest(previous) != parent.textDigest) {
        return;
      }

      _known[parent.id] = previous;
      currentId = parent.id;
    }
  }

  /// Apply the encoded [delta] to [text], or answer null when it is not a delta that applies.
  String? _apply(String delta, String text) => OcptLineDelta.tryDecode(delta)?.applyTo(text);

  /// Undo the encoded [delta] on [text], or answer null when it is not a delta that applies.
  String? _undo(String delta, String text) =>
      OcptLineDelta.tryDecode(delta)?.invert().applyTo(text);
}
