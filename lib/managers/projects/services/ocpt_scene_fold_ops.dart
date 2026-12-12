// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_index_merge_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// How many folds a chain is followed through before it is taken for a cycle.
const _maxChainLength = 32;

/// What the engine does with the rows written under a scene that was folded away, or cut.
///
/// Only the engine path calls it, inside the transaction that applied a changeset: a person's save
/// never does.
abstract final class OcptSceneFoldOps {
  /// Re-point onto the survivor every live row written under a scene that a fold tombstoned.
  ///
  /// The survivor is read through the chain of folds (a scene folded into one that was folded
  /// into another), and a survivor that is deleted, or that is gone, moves nothing: a scene a
  /// person deleted, or that was cut from the text, was never folded, and **no heading is ever
  /// compared** — only a fact a fold wrote moves a row. A source that is live again (a restore, a
  /// revival of its id by the text) is a scene like any other and keeps what is written under it.
  /// The writes are the engine's, so they are quiet, and a second run finds nothing to move.
  static Future<void> followFolds({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
  }) async {
    final survivorOf = await _survivorsOfFolds(database);
    if (survivorOf.isEmpty) {
      return;
    }

    final sources = survivorOf.keys.toList()..sort();
    final withRows = await _scenesWithLiveRows(database, sources);
    for (final source in sources) {
      if (!withRows.contains(source)) {
        continue;
      }

      final survivor = _resolve(survivorOf, source);
      if (survivor == source ||
          !await _isSceneDeleted(database, source, isDeleted: true) ||
          !await _isSceneDeleted(database, survivor, isDeleted: false)) {
        continue;
      }

      await OcptSceneIndexMergeOps.moveChildren(
        database: database,
        sourceSceneId: source,
        targetSceneId: survivor,
        stamps: stamps,
      );
    }
  }

  /// Get the tombstoned scenes of live screenplays that a live shot still names, and that no fold
  /// replaces: a scene another replica cut from the text while somebody wrote a shot under it, or
  /// a scene folded into one that was deleted since.
  ///
  /// The shots are detached the way a save of the text detaches them
  /// (`OcptShotListService.detachShotsFromDeletedScenes`), so that they stay listed.
  static Future<List<OcptSceneRow>> scenesCutUnderShots(OcptProjectDatabase database) async {
    final rows = await database
        .customSelect(
          'SELECT DISTINCT c.id AS id FROM shots s JOIN scenes c ON c.id = s.scene_id '
          'JOIN screenplays p ON p.id = c.screenplay_id '
          'WHERE s.is_deleted = 0 AND c.is_deleted = 1 AND p.is_deleted = 0',
        )
        .get();
    if (rows.isEmpty) {
      return const [];
    }

    final survivorOf = await _survivorsOfFolds(database);
    final cut = <String>[];
    for (final row in rows) {
      final id = row.read<String>('id');
      final survivor = _resolve(survivorOf, id);
      // A scene a fold moves its shots out of is the other path's; the others are cut.
      if (survivor == id || !await _isSceneDeleted(database, survivor, isDeleted: false)) {
        cut.add(id);
      }
    }
    if (cut.isEmpty) {
      return const [];
    }

    return (database.select(database.ocptScenesTable)
          ..where((table) => table.id.isIn(cut))
          ..orderBy([(table) => OrderingTerm.asc(table.id)]))
        .get();
  }

  /// Get the survivor of every scene a live fold fact names, by scene id.
  static Future<Map<String, String>> _survivorsOfFolds(OcptProjectDatabase database) async {
    final folds = await (database.select(
      database.ocptSceneFoldsTable,
    )..where((table) => table.isDeleted.not())).get();

    return {for (final fold in folds) fold.sceneId: fold.survivorId};
  }

  /// Get the scene [sceneId] followed through the chain of folds [survivorOf].
  static String _resolve(Map<String, String> survivorOf, String sceneId) {
    var current = sceneId;
    for (var depth = 0; depth < _maxChainLength; depth++) {
      final next = survivorOf[current];
      if (next == null || next == sceneId) {
        break;
      }
      current = next;
    }

    return current;
  }

  /// Tell whether the scene [sceneId] exists and its tombstone is [isDeleted].
  static Future<bool> _isSceneDeleted(
    OcptProjectDatabase database,
    String sceneId, {
    required bool isDeleted,
  }) async {
    final row = await (database.select(
      database.ocptScenesTable,
    )..where((table) => table.id.equals(sceneId))).getSingleOrNull();

    return row != null && row.isDeleted == isDeleted;
  }

  /// Get the scenes of [sceneIds] under which at least one live row hangs.
  static Future<Set<String>> _scenesWithLiveRows(
    OcptProjectDatabase database,
    List<String> sceneIds,
  ) async {
    final found = <String>{};
    for (final table in const [
      'shots',
      'shot_coverages',
      'breakdown_tags',
      'scene_breakdowns',
      'scene_sets',
      'scene_elements',
      'take_scenes',
      'on_set_notes',
      'assets',
      'shooting_day_blocks',
      'floor_plan_symbols',
    ]) {
      final rows = await database
          .customSelect(
            'SELECT DISTINCT scene_id FROM "$table" WHERE is_deleted = 0 AND scene_id IN '
            '(${List.filled(sceneIds.length, '?').join(', ')})',
            variables: [for (final id in sceneIds) Variable<String>(id)],
          )
          .get();
      found.addAll(rows.map((row) => row.read<String>('scene_id')));
    }

    return found;
  }
}
