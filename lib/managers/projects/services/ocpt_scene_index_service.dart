// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_scene_id.dart';

/// A parsed scene heading paired with the character range of the scene it opens.
///
/// This is an implementation detail of [OcptSceneIndexService.reconcile]: it's the unit the
/// matching algorithm works on, built once per call from a [FountainDocument] before any matching
/// happens.
class _ParsedScene {
  /// The parsed scene heading.
  final FountainSceneHeading heading;

  /// The character offset, in the screenplay's Fountain text, at which the scene starts.
  final int charStart;

  /// The character offset, in the screenplay's Fountain text, one past the last character of the
  /// scene.
  final int charEnd;

  /// Class constructor
  const _ParsedScene({required this.heading, required this.charStart, required this.charEnd});
}

/// Reconcile the `scenes` table of a screenplay against a freshly parsed [FountainDocument].
///
/// {@macro open_cine_prod_tools.OcptSceneIndexService.stability}
///
/// This is the single place responsible for deciding which parsed scene heading corresponds to
/// which existing `scenes` row, so a scene's id stays stable across edits: other features (e.g.
/// scene notes, shot lists) can hold onto that id.
///
/// This service knows nothing about what else references a scene by id: **dependencies never
/// reference their dependents**, so it cannot call into, say, the shot list service directly.
/// [reconcile]'s optional `onScenesDeleted` and `onScenesMerged` callbacks are the places it offers
/// a dependent a hook at the single moment the information a dependent might need (a scene row
/// about to disappear, or to be folded into another) still exists, without this service ever
/// importing or knowing the shape of what that dependent does with it.
///
/// {@macro open_cine_prod_tools.tombstones}
class OcptSceneIndexService extends AbsOcptService {
  /// Class constructor
  const OcptSceneIndexService({required super.logger});

  /// Reconcile the `scenes` table of [screenplayId] in [database] against the scene headings of
  /// [document].
  ///
  /// `scenes` is synchronised for its identity columns (`id`, `screenplayId`, `heading`,
  /// `sceneNumber`, `position`, `isDeleted`), so every write of one of them is stamped through
  /// [stamps]; `charStart` and `charEnd` are local to each replica
  /// (`ocptSynchronisedLocalColumns`) and are recomputed here on every call.
  ///
  /// **Duplicates, on the engine path.** More live rows under a heading than the text holds
  /// occurrences of it are scenes that two replicas each minted: when [isIncomingMerge] is true and
  /// [onScenesMerged] is given, the surplus rows are folded into the one with the lowest id
  /// (`OcptSceneIndexMergeOps.mergeScene`, which also re-points what hung off them and tombstones
  /// them). It never runs on a user's save: a replica mints a scene only for an occurrence that
  /// matches no row, and a deletion syncs as a tombstone, so duplicates only come from rows
  /// received from another replica — and a heading that repeats in a screenplay whose user deletes
  /// one occurrence must lose that scene's row, with its children detached, not fold it into
  /// another.
  ///
  /// What follows depends on who is writing:
  ///
  /// - [isIncomingMerge] false, **a user's save**: the matching happens in three passes, each only
  ///   considering rows/headings that the previous pass left unmatched:
  ///   1. By explicit [FountainSceneHeading.sceneNumber]: an existing row and a parsed heading that
  ///      carry the same non-null scene number are matched, even if their heading text differs.
  ///   2. By exact heading text: an existing row and a parsed heading with the same
  ///      [FountainSceneHeading.headingText] are matched.
  ///   3. By relative order: whatever is left of both sides is paired up in the order it appears
  ///      (i-th still-unmatched existing row with the i-th still-unmatched parsed heading), so a
  ///      plain rename (no number involved) is treated as an edit of the scene at that position
  ///      rather than a delete followed by an insert.
  ///
  ///   Matched rows keep their id and get their `position`/`heading`/`sceneNumber` refreshed.
  ///   Parsed headings left unmatched become new rows, whose id is deterministic
  ///   ([ocptDeterministicSceneId]): two replicas saving the same text mint the same scene. A row
  ///   that exists only as a tombstone under that id is revived. Existing rows left unmatched are
  ///   **tombstoned**; their scene is gone from the screenplay.
  /// - [isIncomingMerge] true, **the engine applying what another replica sent**: only the first
  ///   two passes run, and nothing is created or tombstoned, nor any identity column rewritten —
  ///   every heading of a text another replica wrote arrived with its row, and a replica must not
  ///   destroy a scene in the name of a text it alone holds. Only the local geometry is recomputed.
  ///
  /// [onScenesDeleted], when given, is awaited inside this method's own transaction, immediately
  /// before those rows are tombstoned, and only when there is at least one to tombstone: it is the
  /// single hook a dependent (e.g. `OcptShotListService`, detaching a scene's shots) gets at the
  /// one moment the about-to-vanish rows' data (their heading, in particular) is still available to
  /// copy elsewhere. See the class doc comment for why this is a callback rather than a direct
  /// call.
  ///
  /// Like every method taking the stamps accumulator, it is a participant of its caller's
  /// transaction: a failure of the database, or of a callback, is raised, with the writes of this
  /// call rolled back, and the caller's transaction rolls back with it.
  Future<void> reconcile({
    required OcptProjectDatabase database,
    required String screenplayId,
    required FountainDocument document,
    required OcptRowStampService stamps,
    bool isIncomingMerge = false,
    Future<void> Function(List<OcptSceneRow> scenesAboutToBeDeleted)? onScenesDeleted,
    Future<void> Function({required String sourceSceneId, required String targetSceneId})?
    onScenesMerged,
  }) => database.transaction(() async {
    var existingRows = await _liveRows(database: database, screenplayId: screenplayId);
    final parsedScenes = _buildParsedScenes(document);

    if (onScenesMerged != null && isIncomingMerge) {
      final merged = await _mergeDuplicates(
        rows: existingRows,
        parsedScenes: parsedScenes,
        onScenesMerged: onScenesMerged,
      );
      if (merged) {
        existingRows = await _liveRows(database: database, screenplayId: screenplayId);
      }
    }

    final matches = _matchScenes(
      existingRows: existingRows,
      parsedScenes: parsedScenes,
      isIncomingMerge: isIncomingMerge,
    );

    if (!isIncomingMerge) {
      if (matches.rowsToDelete.isNotEmpty && onScenesDeleted != null) {
        await onScenesDeleted(matches.rowsToDelete);
      }

      for (final row in matches.rowsToDelete) {
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptScenesTable,
          rowId: row.id,
          current: row,
          next: row.copyWith(isDeleted: true),
          stamps: stamps,
        );
      }
    }

    final rowsById = {for (final row in existingRows) row.id: row};
    for (var position = 0; position < parsedScenes.length; position++) {
      final parsedScene = parsedScenes[position];
      final matchedId = matches.idsByHeadingIndex[position];

      final OcptSceneRow? current;
      final OcptSceneRow next;
      if (isIncomingMerge) {
        current = matchedId == null ? null : rowsById[matchedId];
        if (current == null) {
          continue;
        }
        next = current.copyWith(charStart: parsedScene.charStart, charEnd: parsedScene.charEnd);
      } else {
        final id =
            matchedId ??
            ocptDeterministicSceneId(
              screenplayId: screenplayId,
              fountainText: document.sourceText,
              headingIndex: position,
            );
        // A row sitting under the id of a new scene is a tombstone of the very same scene, which
        // typing the heading again revives.
        current = rowsById[id] ?? await _anyRowOf(database: database, id: id);
        next = OcptSceneRow(
          id: id,
          screenplayId: screenplayId,
          position: position,
          heading: parsedScene.heading.headingText,
          sceneNumber: parsedScene.heading.sceneNumber,
          charStart: parsedScene.charStart,
          charEnd: parsedScene.charEnd,
          isDeleted: false,
        );
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptScenesTable,
        rowId: next.id,
        current: current,
        next: next,
        stamps: stamps,
      );
    }
  });

  /// Tombstone every live scene of [screenplayId] and return the ids it tombstoned, the cascade
  /// `OcptScreenplayService.deleteEpisode` reaches for first: everything else the episode carries
  /// off — its shots and coverages, its breakdown — is keyed by `sceneId`, so the caller needs
  /// these ids in hand before it can tombstone any of them.
  ///
  /// **Unguarded**, exactly as `OcptElementsService.tombstoneRoleLinksOfRole` is: its only caller
  /// has already refused the write on a preview connection and is already inside the transaction
  /// removing the episode, so a second guard here would only be able to disagree with the first.
  /// Every tombstone is stamped through [stamps], which that caller owns and flushes.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  Future<List<String>> tombstoneScenesOfScreenplay({
    required OcptProjectDatabase database,
    required String screenplayId,
    required OcptRowStampService stamps,
  }) async {
    final rows = await (database.select(
      database.ocptScenesTable,
    )..where((table) => table.screenplayId.equals(screenplayId) & table.isDeleted.not())).get();
    if (rows.isEmpty) {
      return const [];
    }

    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptScenesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }

    return rows.map((row) => row.id).toList(growable: false);
  }

  /// Get every live scene row of [screenplayId], in position order, ties broken by id.
  Future<List<OcptSceneRow>> _liveRows({
    required OcptProjectDatabase database,
    required String screenplayId,
  }) =>
      (database.select(database.ocptScenesTable)
            ..where((row) => row.screenplayId.equals(screenplayId) & row.isDeleted.not())
            ..orderBy([(row) => OrderingTerm.asc(row.position), (row) => OrderingTerm.asc(row.id)]))
          .get();

  /// Get the row named [id], tombstone or not, or null when there is none.
  Future<OcptSceneRow?> _anyRowOf({required OcptProjectDatabase database, required String id}) =>
      (database.select(
        database.ocptScenesTable,
      )..where((row) => row.id.equals(id))).getSingleOrNull();

  /// Fold the surplus rows of [rows] into the lowest id of their heading, through
  /// [onScenesMerged], and tell whether any was.
  ///
  /// A heading may legitimately name several scenes, so a duplicate cannot be told by the rows
  /// alone: for each heading, the live rows are counted against the occurrences of that heading in
  /// [parsedScenes]. Up to as many rows as occurrences, each row is its own scene — two replicas
  /// that appended different scenes under one heading keep both. Only the rows beyond that count
  /// are one scene minted twice by two replicas: the rows being sorted by id, those past the
  /// count are folded into the first, which every replica computes the same way. A heading the
  /// text no longer holds is left to the matching, which tombstones its rows on a user's save.
  Future<bool> _mergeDuplicates({
    required List<OcptSceneRow> rows,
    required List<_ParsedScene> parsedScenes,
    required Future<void> Function({required String sourceSceneId, required String targetSceneId})
    onScenesMerged,
  }) async {
    final occurrences = <String, int>{};
    for (final scene in parsedScenes) {
      occurrences.update(scene.heading.headingText, (count) => count + 1, ifAbsent: () => 1);
    }

    final idsByHeading = <String, List<String>>{};
    for (final row in rows) {
      idsByHeading.putIfAbsent(row.heading, () => []).add(row.id);
    }

    var merged = false;
    for (final MapEntry(key: heading, value: ids) in idsByHeading.entries) {
      final count = occurrences[heading] ?? 0;
      if (count == 0 || ids.length <= count) {
        continue;
      }

      ids.sort();
      for (final sourceId in ids.skip(count)) {
        await onScenesMerged(sourceSceneId: sourceId, targetSceneId: ids.first);
        merged = true;
      }
    }

    return merged;
  }

  /// Build the ordered list of [_ParsedScene] for [document], computing each scene's character
  /// range as spanning from its heading's start offset to the next scene heading's start offset
  /// (or the end of the document's source text for the last scene).
  static List<_ParsedScene> _buildParsedScenes(FountainDocument document) {
    final headings = document.scenes;

    return [
      for (var i = 0; i < headings.length; i++)
        _ParsedScene(
          heading: headings[i],
          charStart: headings[i].sourceRange.startOffset,
          charEnd: i + 1 < headings.length
              ? headings[i + 1].sourceRange.startOffset
              : document.sourceText.length,
        ),
    ];
  }

  /// Run the matching passes described in [reconcile] and return the resulting plan: the third
  /// one, by relative order, only when [isIncomingMerge] is false.
  static _SceneMatchPlan _matchScenes({
    required List<OcptSceneRow> existingRows,
    required List<_ParsedScene> parsedScenes,
    required bool isIncomingMerge,
  }) {
    final unmatchedRows = List<OcptSceneRow>.of(existingRows);
    final idsByHeadingIndex = List<String?>.filled(parsedScenes.length, null);

    // Pass 1: match by explicit scene number.
    for (var i = 0; i < parsedScenes.length; i++) {
      final sceneNumber = parsedScenes[i].heading.sceneNumber;
      if (sceneNumber == null) {
        continue;
      }

      final matchIndex = unmatchedRows.indexWhere((row) => row.sceneNumber == sceneNumber);
      if (matchIndex != -1) {
        idsByHeadingIndex[i] = unmatchedRows.removeAt(matchIndex).id;
      }
    }

    // Pass 2: match by exact heading text.
    for (var i = 0; i < parsedScenes.length; i++) {
      if (idsByHeadingIndex[i] != null) {
        continue;
      }

      final headingText = parsedScenes[i].heading.headingText;
      final matchIndex = unmatchedRows.indexWhere((row) => row.heading == headingText);
      if (matchIndex != -1) {
        idsByHeadingIndex[i] = unmatchedRows.removeAt(matchIndex).id;
      }
    }

    if (isIncomingMerge) {
      return _SceneMatchPlan(idsByHeadingIndex: idsByHeadingIndex, rowsToDelete: const []);
    }

    // Pass 3: match whatever is left, in relative order.
    final unmatchedHeadingIndexes = [
      for (var i = 0; i < parsedScenes.length; i++)
        if (idsByHeadingIndex[i] == null) i,
    ];
    final pairCount = unmatchedHeadingIndexes.length < unmatchedRows.length
        ? unmatchedHeadingIndexes.length
        : unmatchedRows.length;
    for (var k = 0; k < pairCount; k++) {
      idsByHeadingIndex[unmatchedHeadingIndexes[k]] = unmatchedRows[k].id;
    }

    final rowsToDelete = unmatchedRows.skip(pairCount).toList(growable: false);

    return _SceneMatchPlan(idsByHeadingIndex: idsByHeadingIndex, rowsToDelete: rowsToDelete);
  }
}

/// The outcome of [OcptSceneIndexService._matchScenes]: which existing row (if any) each parsed
/// heading was matched to, and which existing rows are left over and must be deleted.
class _SceneMatchPlan {
  /// The id of the existing row matched to the parsed heading at the same index, or null if that
  /// heading didn't match any existing row and needs a freshly generated id.
  final List<String?> idsByHeadingIndex;

  /// The existing rows that weren't matched to any parsed heading: their scene is gone, so they
  /// are tombstoned.
  final List<OcptSceneRow> rowsToDelete;

  /// Class constructor
  const _SceneMatchPlan({required this.idsByHeadingIndex, required this.rowsToDelete});
}
