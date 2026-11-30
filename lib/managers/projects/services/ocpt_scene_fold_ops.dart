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
  /// The SQL names of the tables whose rows name a scene, and the table of the folds: a changeset
  /// that touches one of them can leave a row under a scene that has been folded away.
  static const touchingTables = {
    'scene_folds',
    'shots',
    'shot_coverages',
    'breakdown_tags',
    'scene_breakdowns',
    'scene_sets',
    'scene_elements',
    'shooting_day_blocks',
    'floor_plan_symbols',
  };

  /// Re-point onto the survivor every live row written under a scene that has a fold fact, and
  /// answer whether it moved any.
  ///
  /// The survivor is read through the chain of folds (a scene folded into one that was folded
  /// into another), and a survivor that is deleted, or that is gone, moves nothing: a scene a
  /// person deleted, or that was cut from the text, was never folded, and **no heading is ever
  /// compared** — only a fact a fold wrote moves a row. The writes are the engine's, so they are
  /// quiet, and a second run finds nothing to move.
  static Future<bool> followFolds({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
  }) async {
    final folds = await (database.select(
      database.ocptSceneFoldsTable,
    )..where((table) => table.isDeleted.not())).get();
    if (folds.isEmpty) {
      return false;
    }

    final survivorOf = {for (final fold in folds) fold.sceneId: fold.survivorId};
    String resolve(String sceneId) {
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

    final sources = survivorOf.keys.toList()..sort();
    final withRows = await _scenesWithLiveRows(database, sources);
    var moved = false;
    for (final source in sources) {
      if (!withRows.contains(source)) {
        continue;
      }

      final survivor = resolve(source);
      final survivorRow = await (database.select(
        database.ocptScenesTable,
      )..where((table) => table.id.equals(survivor) & table.isDeleted.not())).getSingleOrNull();
      if (survivor == source || survivorRow == null) {
        continue;
      }

      await OcptSceneIndexMergeOps.moveChildren(
        database: database,
        sourceSceneId: source,
        targetSceneId: survivor,
        stamps: stamps,
      );
      moved = true;
    }

    return moved;
  }

  /// Get the tombstoned scenes of live screenplays that a live shot still names, and that no fold
  /// replaces: a scene another replica cut from the text while somebody wrote a shot under it.
  ///
  /// The shots are detached the way a save of the text detaches them
  /// (`OcptShotListService.detachShotsFromDeletedScenes`), so that they stay listed.
  static Future<List<OcptSceneRow>> scenesCutUnderShots(OcptProjectDatabase database) async {
    final rows = await database
        .customSelect(
          'SELECT DISTINCT c.id AS id FROM shots s JOIN scenes c ON c.id = s.scene_id '
          'JOIN screenplays p ON p.id = c.screenplay_id '
          'WHERE s.is_deleted = 0 AND c.is_deleted = 1 AND p.is_deleted = 0 '
          'AND s.scene_id NOT IN (SELECT scene_id FROM scene_folds WHERE is_deleted = 0)',
        )
        .get();
    if (rows.isEmpty) {
      return const [];
    }

    return (database.select(database.ocptScenesTable)
          ..where((table) => table.id.isIn(rows.map((row) => row.read<String>('id')).toList()))
          ..orderBy([(table) => OrderingTerm.asc(table.id)]))
        .get();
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
