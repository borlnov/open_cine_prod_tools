// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fold_merged_tables.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_diff.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_version.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';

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
  /// - `scene_breakdowns` (a scene has one): *source*'s row is re-pointed when *target* has none;
  ///   otherwise what the user wrote on it moves to *target*'s first — the status further along,
  ///   the notes joined (*target*'s first, a blank line between, when both differ) — and it is
  ///   tombstoned.
  /// - `scene_sets` (a scene is linked to a set once): *source*'s link is tombstoned when *target*
  ///   already has the same set live, and re-pointed otherwise.
  /// - `take_scenes` (a sound-only take is linked to a scene once): *source*'s link is tombstoned
  ///   when the take already has *target* live, and re-pointed otherwise.
  /// - `scene_elements` (a scene is linked to an element once): re-pointed, or, when *target*
  ///   already has the element, folded into that link — the larger quantity, the notes joined as
  ///   above — and tombstoned.
  /// - `shots`, `shot_coverages`, `breakdown_tags`, `shooting_day_blocks` and
  ///   `floor_plan_symbols`: each row is its own object, so each one is simply re-pointed.
  /// - `on_set_notes`: a continuity note about *source* (its `sceneId` set) is its own object too,
  ///   and is re-pointed.
  /// - `assets`: an on-set photo about *source* (its `sceneId` set) is its own object too, and is
  ///   re-pointed.
  ///
  /// The fold is also recorded, as a `scene_folds` row (*source* folded into *target*), so that a
  /// row another replica writes later under *source* follows *target*.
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

    await moveChildren(
      database: database,
      sourceSceneId: sourceSceneId,
      targetSceneId: targetSceneId,
      stamps: stamps,
    );

    // The source goes last, once everything it carried has moved.
    await _write(
      database: database,
      table: database.ocptScenesTable,
      rowId: sourceSceneId,
      current: source,
      next: source.copyWith(isDeleted: true),
      stamps: stamps,
    );

    // The fold is a fact: a row another replica writes later under the source follows the target
    // (`OcptSceneFoldOps.followFolds`).
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptSceneFoldsTable,
      rowId: sourceSceneId,
      current: await (database.select(
        database.ocptSceneFoldsTable,
      )..where((table) => table.sceneId.equals(sourceSceneId))).getSingleOrNull(),
      next: OcptSceneFoldRow(sceneId: sourceSceneId, survivorId: targetSceneId, isDeleted: false),
      stamps: stamps,
    );
  }

  /// Re-point every live row that names scene [sourceSceneId] onto scene [targetSceneId], merging
  /// what the user wrote on the one-per-scene rows into the target's (see [mergeScene] for what
  /// moves and how), without looking at either scene's own row: the source may be tombstoned
  /// already, which is the case of a row written under a scene that was folded away.
  static Future<void> moveChildren({
    required OcptProjectDatabase database,
    required String sourceSceneId,
    required String targetSceneId,
    required OcptRowStampService stamps,
  }) async {
    await _mergeBreakdowns(database, sourceSceneId, targetSceneId, stamps);
    await _mergeSetLinks(database, sourceSceneId, targetSceneId, stamps);
    await _mergeElementLinks(database, sourceSceneId, targetSceneId, stamps);
    await _mergeTakeSceneLinks(database, sourceSceneId, targetSceneId, stamps);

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

    final notes = await (database.select(
      database.ocptOnSetNotesTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    for (final row in notes) {
      await _write(
        database: database,
        table: database.ocptOnSetNotesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(sceneId: Value(targetSceneId)),
        stamps: stamps,
      );
    }

    final photos = await (database.select(
      database.ocptAssetsTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    for (final row in photos) {
      await _write(
        database: database,
        table: database.ocptAssetsTable,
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
    var target = targetRows.firstOrNull;
    for (final row in sourceRows) {
      if (target == null) {
        await _write(
          database: database,
          table: database.ocptSceneBreakdownsTable,
          rowId: row.id,
          current: row,
          next: row.copyWith(sceneId: targetSceneId),
          stamps: stamps,
        );
        target = row.copyWith(sceneId: targetSceneId);
        continue;
      }

      // Both scenes were broken down: what the user wrote on either is kept before the row goes.
      final merged = target.copyWith(
        status: _furtherStatus(target.status, row.status),
        notes: _joinedText(target.notes, row.notes),
      );
      await _write(
        database: database,
        table: database.ocptSceneBreakdownsTable,
        rowId: target.id,
        current: target,
        next: merged,
        stamps: stamps,
      );
      target = merged;
      await _write(
        database: database,
        table: database.ocptSceneBreakdownsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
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

  /// Merge the links of the sound-only takes to *source* into the ones to *target*, one link per
  /// take.
  static Future<void> _mergeTakeSceneLinks(
    OcptProjectDatabase database,
    String sourceSceneId,
    String targetSceneId,
    OcptRowStampService stamps,
  ) async {
    final sourceRows = await (database.select(
      database.ocptTakeScenesTable,
    )..where((table) => table.sceneId.equals(sourceSceneId) & table.isDeleted.not())).get();
    if (sourceRows.isEmpty) {
      return;
    }

    final targetRows = await (database.select(
      database.ocptTakeScenesTable,
    )..where((table) => table.sceneId.equals(targetSceneId) & table.isDeleted.not())).get();
    final taken = targetRows.map((row) => row.takeId).toSet();
    for (final row in sourceRows) {
      await _write(
        database: database,
        table: database.ocptTakeScenesTable,
        rowId: row.id,
        current: row,
        next: taken.add(row.takeId)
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
    final targetByElement = {for (final row in targetRows) row.elementId: row};
    for (final row in sourceRows) {
      final target = targetByElement[row.elementId];
      if (target == null) {
        await _write(
          database: database,
          table: database.ocptSceneElementsTable,
          rowId: row.id,
          current: row,
          next: row.copyWith(sceneId: targetSceneId),
          stamps: stamps,
        );
        targetByElement[row.elementId] = row.copyWith(sceneId: targetSceneId);
        continue;
      }

      final merged = target.copyWith(
        quantity: _largerQuantity(target.quantity, row.quantity),
        notes: _joinedText(target.notes, row.notes),
      );
      await _write(
        database: database,
        table: database.ocptSceneElementsTable,
        rowId: target.id,
        current: target,
        next: merged,
        stamps: stamps,
      );
      targetByElement[row.elementId] = merged;
      await _write(
        database: database,
        table: database.ocptSceneElementsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }

  /// Get the breakdown status that is further along: done, then in progress, then to do.
  static OcptBreakdownSceneStatus _furtherStatus(
    OcptBreakdownSceneStatus first,
    OcptBreakdownSceneStatus second,
  ) => first.index >= second.index ? first : second;

  /// Get [target] and [source] as one text: whichever is empty gives way to the other, equal texts
  /// stay as one, and two different ones are kept both, [target]'s first, a blank line between.
  static String _joinedText(String target, String source) {
    if (source.isEmpty || source == target) {
      return target;
    }

    return target.isEmpty ? source : '$target\n\n$source';
  }

  /// Get the larger of two quantities, decimal numbers stored as text: an empty one gives way to
  /// the other, and a text that is no number keeps [target]'s.
  static String _largerQuantity(String target, String source) {
    if (target.isEmpty) {
      return source;
    }

    final targetValue = double.tryParse(target);
    final sourceValue = double.tryParse(source);
    if (targetValue == null || sourceValue == null) {
      return target;
    }

    return sourceValue > targetValue ? source : target;
  }

  /// Write [next] over [current] in [table], stamped through [stamps].
  ///
  /// A row of the tables that hold what people typed (`ocptFoldMergedTables`) first has the typist
  /// of each column it changes recorded (`OcptFoldTypistsTable`), since the stamp the fold writes
  /// is the engine's own.
  static Future<void> _write<D extends DataClass>({
    required OcptProjectDatabase database,
    required TableInfo<Table, D> table,
    required String rowId,
    required D current,
    required D next,
    required OcptRowStampService stamps,
  }) async {
    final typists = ocptFoldMergedTables.contains(table.actualTableName)
        ? await _typistsOf(
            database: database,
            tableName: table.actualTableName,
            rowId: rowId,
            columns: ocptChangedColumnNames(from: current.toJson(), to: next.toJson()),
            deviceId: stamps.deviceId,
          )
        : const <String, String>{};
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: table,
      rowId: rowId,
      current: current,
      next: next,
      stamps: stamps,
    );
    for (final MapEntry(key: column, value: typist) in typists.entries) {
      await database
          .into(database.ocptFoldTypistsTable)
          .insertOnConflictUpdate(
            OcptFoldTypistsTableCompanion.insert(
              deviceId: stamps.deviceId,
              version: stamps.version,
              targetTableName: table.actualTableName,
              rowId: rowId,
              columnName: column,
              typistDeviceId: typist,
            ),
          );
    }
  }

  /// Get, for each of [columns] of the row [rowId] of [tableName], the device that typed what the
  /// column holds: the writer of its stamp, or the typist recorded for it when that stamp was this
  /// replica's own fold. The tombstone has the typist of the last text typed in the row.
  static Future<Map<String, String>> _typistsOf({
    required OcptProjectDatabase database,
    required String tableName,
    required String rowId,
    required Iterable<String> columns,
    required String deviceId,
  }) async {
    final stamps = await (database.select(
      database.ocptRowFieldVersionsTable,
    )..where((stamp) => stamp.targetTableName.equals(tableName) & stamp.rowId.equals(rowId))).get();
    final byColumn = {for (final stamp in stamps) stamp.columnName: stamp};

    Future<(String, int)?> typistOf(String column) async {
      final stamp = byColumn[column];
      if (stamp == null || stamp.version == ocptFloorStampVersion) {
        return null;
      }
      final recorded = stamp.deviceId == deviceId
          ? await (database.select(database.ocptFoldTypistsTable)..where(
                  (row) =>
                      row.deviceId.equals(deviceId) &
                      row.version.equals(stamp.version) &
                      row.targetTableName.equals(tableName) &
                      row.rowId.equals(rowId) &
                      row.columnName.equals(column),
                ))
                .getSingleOrNull()
          : null;

      return (recorded?.typistDeviceId ?? stamp.deviceId, stamp.version);
    }

    final found = <String, String>{};
    for (final column in columns) {
      if (column == 'isDeleted') {
        (String, int)? last;
        for (final text in const ['notes', 'quantity', 'status']) {
          final typist = await typistOf(text);
          if (typist != null && (last == null || typist.$2 > last.$2)) {
            last = typist;
          }
        }
        if (last != null) {
          found[column] = last.$1;
        }
        continue;
      }

      final typist = await typistOf(column);
      if (typist != null) {
        found[column] = typist.$1;
      }
    }

    return found;
  }
}
