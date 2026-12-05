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

  /// How many revisions of a chain lie between two checkpoints: the most deltas a rebuild applies
  /// from a text it already has.
  static const checkpointInterval = 50;

  /// How many aligned checkpoints are kept for a screenplay, the deepest ones: what is merged is
  /// almost always close to the head, and each checkpoint is the whole text, so keeping one for
  /// every [checkpointInterval] revisions would grow the file, and the memory of every merge, with
  /// the length of the history.
  static const maxCheckpoints = 4;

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

  /// Load the checkpoint texts of the screenplay [screenplayId], by revision id.
  static Future<Map<String, String>> loadCheckpoints({
    required OcptProjectDatabase database,
    required String screenplayId,
  }) async {
    final rows = await (database.select(
      database.ocptScreenplayTextCheckpointsTable,
    )..where((table) => table.screenplayId.equals(screenplayId))).get();

    return {for (final row in rows) row.revisionId: row.checkpointText};
  }

  /// Keep [checkpoints], the texts of revisions of the screenplay [screenplayId], and forget every
  /// one that is neither in [keepIds], the leaves of the head, nor among the [maxCheckpoints]
  /// deepest of those a multiple of [checkpointInterval] deep.
  static Future<void> saveCheckpoints({
    required OcptProjectDatabase database,
    required String screenplayId,
    required Map<String, ({int depth, String text})> checkpoints,
    required Iterable<String> keepIds,
  }) async {
    for (final MapEntry(:key, :value) in checkpoints.entries) {
      await database
          .into(database.ocptScreenplayTextCheckpointsTable)
          .insertOnConflictUpdate(
            OcptScreenplayTextCheckpointsTableCompanion.insert(
              revisionId: key,
              screenplayId: screenplayId,
              depth: value.depth,
              checkpointText: value.text,
            ),
          );
    }

    final table = database.ocptScreenplayTextCheckpointsTable;
    final stored =
        await (database.selectOnly(table)
              ..addColumns([table.revisionId, table.depth])
              ..where(table.screenplayId.equals(screenplayId))
              ..orderBy([OrderingTerm.desc(table.depth), OrderingTerm.asc(table.revisionId)]))
            .get();
    final alignedIds = [
      for (final row in stored)
        if (row.read(table.depth)! % checkpointInterval == 0) row.read(table.revisionId)!,
    ];

    await (database.delete(table)..where(
          (row) =>
              row.screenplayId.equals(screenplayId) &
              row.revisionId.isNotIn([...keepIds, ...alignedIds.take(maxCheckpoints)]),
        ))
        .go();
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
    isEmpty: row.parentId != null && (OcptLineDelta.tryDecode(row.delta)?.isEmpty ?? false),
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
  /// - A text equal to the head's changes nothing, unless [isForced]: a decision is recorded in a
  ///   revision of its own, with an empty delta when it left the text alone.
  static Future<OcptScreenplaySyncHeadRow?> seal({
    required OcptProjectDatabase database,
    required String screenplayId,
    required String workingText,
    required OcptRowStampService stamps,
    required String deviceId,
    bool isForced = false,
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

    if (head.headText == workingText && !isForced) {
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
    stepId: conflict.stepId,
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
    isFromRestore: false,
    detectedAt: detectedAt,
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
/// parent, or the merge of its parents ([foldTextOf]) — and a root's is its delta. A text is
/// rebuilt from the **nearest text already known**: the head, a checkpoint
/// ([OcptScreenplayLineage.checkpointInterval]), a root, or a revision written over several
/// parents. Climbing from the target up its first parents finds it, and the deltas are applied
/// back down on the lines of the text, split once, so the cost follows the distance to that text
/// and not the length of the history. Only the digest of the target, and of the checkpoints made
/// on the way ([takeNewCheckpoints]), is checked: a delta that does not apply, or a text that does
/// not match its digest, answers null and the merge waits.
class OcptRevisionTexts {
  /// The graph of the revisions.
  final OcptRevisionGraph graph;

  /// The revisions of the screenplay, by id.
  final Map<String, OcptScreenplayRevisionRow> _rows;

  /// The texts found so far, by revision id: the head, the checkpoints, and what was asked for.
  final Map<String, String> _known;

  /// The merged texts found so far, by the ids merged.
  final Map<String, String?> _folds;

  /// The length of the chain of first parents of the revisions looked at so far.
  final Map<String, int> _depths;

  /// The checkpoints made since this resolver was built, by revision id.
  final Map<String, ({int depth, String text})> _newCheckpoints;

  /// Build the resolver of [rows], knowing that the leaves [headIds] merge into [headText] and
  /// that [checkpoints] are the texts of some revisions.
  OcptRevisionTexts({
    required Map<String, OcptScreenplayRevisionRow> rows,
    required List<String> headIds,
    required String? headText,
    Map<String, String> checkpoints = const {},
  }) : _rows = rows,
       graph = OcptScreenplayLineage.graphOf(rows),
       _known = {
         ...checkpoints,
         if (headIds.length == 1 && headText != null) headIds.single: headText,
       },
       _folds = {
         if (headIds.length > 1 && headText != null)
           OcptScreenplayLineage.joinIds(headIds): headText,
       },
       _depths = {},
       _newCheckpoints = {};

  /// Get the row of the revision [id], or null when it is unknown.
  OcptScreenplayRevisionRow? rowOf(String id) => _rows[id];

  /// Get the checkpoints made since this resolver was built, and forget them.
  Map<String, ({int depth, String text})> takeNewCheckpoints() {
    final taken = Map.of(_newCheckpoints);
    _newCheckpoints.clear();

    return taken;
  }

  /// Get the length of the chain of first parents from the revision [id] down to its root.
  int depthOf(String id) {
    final chain = <String>[];
    var current = id;
    var depth = -1;
    while (true) {
      final known = _depths[current];
      if (known != null) {
        depth = known;
        break;
      }

      final row = _rows[current];
      if (row == null) {
        break;
      }

      chain.add(current);
      final parentId = row.parentId;
      if (parentId == null) {
        break;
      }

      current = parentId;
    }

    for (final step in chain.reversed) {
      depth++;
      _depths[step] = depth;
    }

    return _depths[id] ?? 0;
  }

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

    // Climb from [id] to a text already known, a root, or a revision written over several
    // parents, remembering the single-parent steps to apply back down.
    final steps = <OcptScreenplayRevisionRow>[];
    var currentId = id;
    String? anchor;
    while (anchor == null) {
      final cached = _known[currentId];
      if (cached != null) {
        anchor = cached;
        break;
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

        anchor = row.delta;
        _known[row.id] = anchor;
      } else if (parents.length > 1) {
        final base = foldTextOf(parents);
        final next = base == null ? null : OcptLineDelta.tryDecode(row.delta)?.applyTo(base);
        if (next == null || ocptTextDigest(next) != row.textDigest) {
          return null;
        }

        anchor = next;
        _known[row.id] = anchor;
      } else {
        steps.add(row);
        currentId = parents.single;
      }
    }

    var lines = anchor.split('\n');
    for (var index = steps.length - 1; index >= 0; index--) {
      final row = steps[index];
      final next = OcptLineDelta.tryDecode(row.delta)?.applyToLines(lines);
      if (next == null) {
        return null;
      }

      lines = next;
      final isTarget = index == 0;
      final depth = isTarget ? 0 : depthOf(row.id);
      if (!isTarget &&
          index < OcptScreenplayLineage.maxCheckpoints * OcptScreenplayLineage.checkpointInterval &&
          depth % OcptScreenplayLineage.checkpointInterval == 0) {
        final text = lines.join('\n');
        if (ocptTextDigest(text) != row.textDigest) {
          return null;
        }

        _known[row.id] = text;
        _newCheckpoints[row.id] = (depth: depth, text: text);
      }
    }

    final text = lines.join('\n');
    if (ocptTextDigest(text) != _rows[id]!.textDigest) {
      return null;
    }

    _known[id] = text;

    return text;
  }
}
