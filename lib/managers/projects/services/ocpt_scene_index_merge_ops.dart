// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// The merge of one scene row into another, with everything that names either.
///
/// What `OcptScreenplayService` hands `OcptSceneIndexService.reconcile` as its `onScenesMerged`
/// hook; the sibling of `OcptRoleIndexMergeOps`, for a scene instead of a role.
abstract final class OcptSceneIndexMergeOps {
  /// Merge scene [sourceSceneId] into scene [targetSceneId]: every live row naming *source* is
  /// re-pointed onto *target* — deduped where *target* already has the equivalent — and *source* is
  /// tombstoned last.
  ///
  /// **Purely mechanical**, like `OcptRoleIndexMergeOps.mergeRole`: it merges *source* into
  /// *target* exactly as given, and never decides which of the two survives. The caller picks the
  /// pair, and does it the same way on every replica (the lowest id survives), which is what makes
  /// two replicas that merge the same pair write the very same rows. A no-op when the two ids are
  /// equal, or when either scene is missing or already tombstoned.
  ///
  /// What moves, table by table — every one of these names a scene through a `sceneId` column:
  /// - `scene_breakdowns` (a scene has one): *source*'s row is tombstoned when *target* has a live
  ///   one, and re-pointed otherwise.
  /// - `scene_sets` and `scene_elements` (a scene is linked to a set, or to an element, once):
  ///   *source*'s link is tombstoned when *target* already has the same set or element live, and
  ///   re-pointed otherwise.
  /// - `shots`, `shot_coverages`, `breakdown_tags`, `shooting_day_blocks` and
  ///   `floor_plan_symbols`: each row is its own object, so each one is simply re-pointed.
  ///
  /// Every write is stamped through [stamps], which the caller owns: it must already be seeded,
  /// runs
  /// inside the caller's transaction, and is flushed by the caller once. A merged scene is never
  /// deleted (`docs/adr/0010-sync-ready-data-model-prerequisites.md`): the tombstone it leaves is
  /// what a later changeset naming it resolves against.
  static Future<void> mergeScene({
    required OcptProjectDatabase database,
    required String sourceSceneId,
    required String targetSceneId,
    required OcptRowStampService stamps,
  }) async {
    if (sourceSceneId == targetSceneId) {
      return;
    }

    final source = await (database.select(
      database.ocptScenesTable,
    )..where((table) => table.id.equals(sourceSceneId) & table.isDeleted.not())).getSingleOrNull();
    final target = await (database.select(
      database.ocptScenesTable,
    )..where((table) => table.id.equals(targetSceneId) & table.isDeleted.not())).getSingleOrNull();
    if (source == null || target == null) {
      return;
    }

    await _mergeBreakdowns(database, sourceSceneId, targetSceneId, stamps);
    await _mergeSetLinks(database, sourceSceneId, targetSceneId, stamps);
    await _mergeElementLinks(database, sourceSceneId, targetSceneId, stamps);

    final shots = await (database.select(
      database.ocptShotsTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    for (final row in shots) {
      await _write(
        database: database,
        table: database.ocptShotsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(sceneId: Value(targetSceneId)),
        stamps: stamps,
      );
    }

    final coverages = await (database.select(
      database.ocptShotCoveragesTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    for (final row in coverages) {
      await _write(
        database: database,
        table: database.ocptShotCoveragesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(sceneId: targetSceneId),
        stamps: stamps,
      );
    }

    final tags = await (database.select(
      database.ocptBreakdownTagsTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    for (final row in tags) {
      await _write(
        database: database,
        table: database.ocptBreakdownTagsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(sceneId: targetSceneId),
        stamps: stamps,
      );
    }

    final blocks = await (database.select(
      database.ocptShootingDayBlocksTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    for (final row in blocks) {
      await _write(
        database: database,
        table: database.ocptShootingDayBlocksTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(sceneId: Value(targetSceneId)),
        stamps: stamps,
      );
    }

    final symbols = await (database.select(
      database.ocptFloorPlanSymbolsTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    for (final row in symbols) {
      await _write(
        database: database,
        table: database.ocptFloorPlanSymbolsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(sceneId: Value(targetSceneId)),
        stamps: stamps,
      );
    }

    // The source goes last, once everything it carried has moved.
    await _write(
      database: database,
      table: database.ocptScenesTable,
      rowId: sourceSceneId,
      current: source,
      next: source.copyWith(isDeleted: true),
      stamps: stamps,
    );
  }

  /// Merge the breakdown row of *source* into *target*'s: a scene has at most one live one.
  static Future<void> _mergeBreakdowns(
    OcptProjectDatabase database,
    String sourceSceneId,
    String targetSceneId,
    OcptRowStampService stamps,
  ) async {
    final sourceRows = await (database.select(
      database.ocptSceneBreakdownsTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    if (sourceRows.isEmpty) {
      return;
    }

    final targetRows = await (database.select(
      database.ocptSceneBreakdownsTable,
    )..where((table) => table.sceneId.equals(targetSceneId) & table.isDeleted.not())).get();
    var taken = targetRows.isNotEmpty;
    for (final row in sourceRows) {
      await _write(
        database: database,
        table: database.ocptSceneBreakdownsTable,
        rowId: row.id,
        current: row,
        next: taken ? row.copyWith(isDeleted: true) : row.copyWith(sceneId: targetSceneId),
        stamps: stamps,
      );
      taken = true;
    }
  }

  /// Merge the set links of *source* into *target*'s, one link per set.
  static Future<void> _mergeSetLinks(
    OcptProjectDatabase database,
    String sourceSceneId,
    String targetSceneId,
    OcptRowStampService stamps,
  ) async {
    final sourceRows = await (database.select(
      database.ocptSceneSetsTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    if (sourceRows.isEmpty) {
      return;
    }

    final targetRows = await (database.select(
      database.ocptSceneSetsTable,
    )..where((table) => table.sceneId.equals(targetSceneId) & table.isDeleted.not())).get();
    final taken = targetRows.map((row) => row.setId).toSet();
    for (final row in sourceRows) {
      await _write(
        database: database,
        table: database.ocptSceneSetsTable,
        rowId: row.id,
        current: row,
        next: taken.add(row.setId)
            ? row.copyWith(sceneId: targetSceneId)
            : row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }

  /// Merge the element links of *source* into *target*'s, one link per element.
  static Future<void> _mergeElementLinks(
    OcptProjectDatabase database,
    String sourceSceneId,
    String targetSceneId,
    OcptRowStampService stamps,
  ) async {
    final sourceRows = await (database.select(
      database.ocptSceneElementsTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    if (sourceRows.isEmpty) {
      return;
    }

    final targetRows = await (database.select(
      database.ocptSceneElementsTable,
    )..where((table) => table.sceneId.equals(targetSceneId) & table.isDeleted.not())).get();
    final taken = targetRows.map((row) => row.elementId).toSet();
    for (final row in sourceRows) {
      await _write(
        database: database,
        table: database.ocptSceneElementsTable,
        rowId: row.id,
        current: row,
        next: taken.add(row.elementId)
            ? row.copyWith(sceneId: targetSceneId)
            : row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }

  /// Write [next] over [current] in [table], stamped through [stamps].
  static Future<void> _write<D extends DataClass>({
    required OcptProjectDatabase database,
    required TableInfo<Table, D> table,
    required String rowId,
    required D current,
    required D next,
    required OcptRowStampService stamps,
  }) => OcptRowStampService.writeAndStamp(
    database: database,
    table: table,
    rowId: rowId,
    current: current,
    next: next,
    stamps: stamps,
  );
}
