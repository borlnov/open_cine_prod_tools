// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_index_merge_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';

/// Run the tests of the merge of one scene row into another: what the user wrote on the rows of
/// the scene that goes is kept.
void main() {
  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: 'screenplay-1',
            title: 'Draft',
            updatedAt: DateTime.utc(2026),
          ),
        );
    for (final id in ['scene-a', 'scene-b']) {
      await database
          .into(database.ocptScenesTable)
          .insert(
            OcptScenesTableCompanion.insert(
              id: id,
              screenplayId: 'screenplay-1',
              position: 0,
              heading: 'INT. HOUSE - DAY',
              charStart: 0,
              charEnd: 1,
            ),
          );
    }
    await database
        .into(database.ocptElementsTable)
        .insert(
          OcptElementsTableCompanion.insert(
            id: 'element-1',
            category: OcptElementCategory.values.first,
            name: 'Chair',
            sourceKind: OcptElementSourceKind.values.first,
          ),
        );
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> merge() async {
    final stamps = await OcptRowStampService.seed(database: database, deviceId: 'device-1');
    await OcptSceneIndexMergeOps.mergeScene(
      database: database,
      sourceSceneId: 'scene-b',
      targetSceneId: 'scene-a',
      stamps: stamps,
    );
    await stamps.flush(database);
  }

  Future<void> addBreakdown(
    String id,
    String sceneId, {
    required OcptBreakdownSceneStatus status,
    required String notes,
  }) => database
      .into(database.ocptSceneBreakdownsTable)
      .insert(
        OcptSceneBreakdownsTableCompanion.insert(
          id: id,
          sceneId: sceneId,
          status: Value(status),
          notes: Value(notes),
        ),
      );

  test('two breakdowns become one: the status furthest along, the notes of both', () async {
    await addBreakdown(
      'bd-a',
      'scene-a',
      status: OcptBreakdownSceneStatus.inProgress,
      notes: 'Target note',
    );
    await addBreakdown(
      'bd-b',
      'scene-b',
      status: OcptBreakdownSceneStatus.done,
      notes: 'Source note',
    );

    await merge();

    final rows = {
      for (final row in await database.select(database.ocptSceneBreakdownsTable).get()) row.id: row,
    };
    expect(rows['bd-a']!.status, OcptBreakdownSceneStatus.done);
    expect(rows['bd-a']!.notes, 'Target note\n\nSource note');
    expect(rows['bd-a']!.isDeleted, isFalse);
    expect(rows['bd-b']!.isDeleted, isTrue);
  });

  test('an empty note gives way, and equal notes stay one', () async {
    await addBreakdown('bd-a', 'scene-a', status: OcptBreakdownSceneStatus.toDo, notes: '');
    await addBreakdown('bd-b', 'scene-b', status: OcptBreakdownSceneStatus.toDo, notes: 'Kept');

    await merge();

    final kept = await (database.select(
      database.ocptSceneBreakdownsTable,
    )..where((table) => table.id.equals('bd-a'))).getSingle();
    expect(kept.notes, 'Kept');
  });

  test('two links to one element become one: the larger quantity, the notes of both', () async {
    await database
        .into(database.ocptSceneElementsTable)
        .insert(
          OcptSceneElementsTableCompanion.insert(
            id: 'link-a',
            sceneId: 'scene-a',
            elementId: 'element-1',
            quantity: const Value('2'),
            notes: const Value('Target'),
          ),
        );
    await database
        .into(database.ocptSceneElementsTable)
        .insert(
          OcptSceneElementsTableCompanion.insert(
            id: 'link-b',
            sceneId: 'scene-b',
            elementId: 'element-1',
            quantity: const Value('10'),
            notes: const Value('Source'),
          ),
        );

    await merge();

    final rows = {
      for (final row in await database.select(database.ocptSceneElementsTable).get()) row.id: row,
    };
    expect(rows['link-a']!.quantity, '10');
    expect(rows['link-a']!.notes, 'Target\n\nSource');
    expect(rows['link-b']!.isDeleted, isTrue);
  });
}
