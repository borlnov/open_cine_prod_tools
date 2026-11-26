// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_index_merge_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_index_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_scene_id.dart';

/// Run the tests of the scene index as a synchronised table: stamps, deterministic ids, the
/// engine path and the merge of duplicate scenes.
void main() {
  const service = OcptSceneIndexService(logger: SilentLogger());
  const screenplayId = 'screenplay-1';
  const text = 'INT. HOUSE - DAY\n\nAction.\n\nEXT. STREET - NIGHT\n\nAction.';

  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: screenplayId,
            title: 'Draft',
            updatedAt: DateTime.utc(2026),
          ),
        );
    await database
        .into(database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(id: 'shot-1', screenplayId: screenplayId, position: 0),
        );
  });

  tearDown(() async {
    await database.close();
  });

  Future<OcptRowStampService> seed() =>
      OcptRowStampService.seed(database: database, deviceId: 'device-1');

  Future<void> reconcile(
    String source, {
    bool isIncomingMerge = false,
    bool merging = true,
    OcptRowStampService? stamps,
  }) async {
    final theStamps = stamps ?? await seed();
    await service.reconcile(
      database: database,
      screenplayId: screenplayId,
      document: const FountainParser().parse(source),
      stamps: theStamps,
      isIncomingMerge: isIncomingMerge,
      onScenesMerged: merging
          ? ({required sourceSceneId, required targetSceneId}) => OcptSceneIndexMergeOps.mergeScene(
              database: database,
              sourceSceneId: sourceSceneId,
              targetSceneId: targetSceneId,
              stamps: theStamps,
            )
          : null,
    );
    await theStamps.flush(database);
  }

  Future<List<OcptSceneRow>> allScenes() => (database.select(
    database.ocptScenesTable,
  )..orderBy([(row) => OrderingTerm.asc(row.id)])).get();

  Future<List<OcptSceneRow>> liveScenes() async =>
      (await allScenes()).where((row) => !row.isDeleted).toList()
        ..sort((a, b) => a.position.compareTo(b.position));

  test('a new scene gets the deterministic id of its text and index', () async {
    await reconcile(text);

    final scenes = await liveScenes();
    expect(scenes.map((row) => row.id), [
      for (var index = 0; index < 2; index++)
        ocptDeterministicSceneId(
          screenplayId: screenplayId,
          fountainText: text,
          headingIndex: index,
        ),
    ]);
  });

  test('two replicas saving the same text mint the same scenes', () async {
    final other = OcptProjectDatabase.memory();
    addTearDown(other.close);
    await other
        .into(other.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: screenplayId,
            title: 'Draft',
            updatedAt: DateTime.utc(2026),
          ),
        );
    await reconcile(text);
    final otherStamps = await OcptRowStampService.seed(database: other, deviceId: 'device-2');
    await service.reconcile(
      database: other,
      screenplayId: screenplayId,
      document: const FountainParser().parse(text),
      stamps: otherStamps,
    );

    final idsOther = (await other.select(other.ocptScenesTable).get()).map((row) => row.id);
    expect(idsOther, unorderedEquals((await allScenes()).map((row) => row.id)));
  });

  test('stamps the identity of a scene and never its geometry', () async {
    await reconcile(text);

    final stamped = (await database.select(database.ocptRowFieldVersionsTable).get())
        .where((row) => row.targetTableName == 'scenes')
        .map((row) => row.columnName)
        .toSet();

    expect(stamped, containsAll(['id', 'heading', 'position', 'isDeleted']));
    expect(stamped, isNot(contains('charStart')));
    expect(stamped, isNot(contains('charEnd')));
  });

  test('a scene typed again after it was removed revives its tombstone', () async {
    await reconcile(text);
    final before = (await liveScenes()).map((row) => row.id).toList();

    await reconcile('INT. HOUSE - DAY\n\nAction.');
    expect((await liveScenes()), hasLength(1));
    await reconcile(text);

    expect((await liveScenes()).map((row) => row.id), before);
    expect(await allScenes(), hasLength(2));
  });

  test('the engine path neither creates nor tombstones a scene, and only measures', () async {
    await reconcile(text);
    final before = await liveScenes();

    await reconcile('EXT. ROOF - DAY\n\nAction.\n\n$text', isIncomingMerge: true);

    final after = await liveScenes();
    expect(after.map((row) => row.id), before.map((row) => row.id));
    expect(after.map((row) => row.heading), before.map((row) => row.heading));
    expect(after.map((row) => row.position), before.map((row) => row.position));
    expect(after.first.charStart, isNot(before.first.charStart));

    await reconcile('Nothing at all.', isIncomingMerge: true);
    expect(await liveScenes(), hasLength(2));
  });

  group('duplicate scenes', () {
    Future<void> insertTwin() => database
        .into(database.ocptScenesTable)
        .insert(
          OcptScenesTableCompanion.insert(
            id: 'zzz-twin',
            screenplayId: screenplayId,
            position: 0,
            heading: 'INT. HOUSE - DAY',
            charStart: 0,
            charEnd: 5,
          ),
        );

    test('are folded into the lowest id, and what hung off the other is re-pointed', () async {
      await reconcile(text);
      final lowest = (await liveScenes()).first.id;
      await insertTwin();
      // `zzz-twin` sorts above any hex id, so the original survives.
      await (database.update(
        database.ocptShotsTable,
      )).write(const OcptShotsTableCompanion(sceneId: Value('zzz-twin')));

      await reconcile(text, isIncomingMerge: true);

      final live = await liveScenes();
      expect(live, hasLength(2));
      expect(live.first.id, lowest);
      expect((await allScenes()).firstWhere((row) => row.id == 'zzz-twin').isDeleted, isTrue);
      expect((await database.select(database.ocptShotsTable).getSingle()).sceneId, lowest);
    });

    test(
      'are never folded by a user save: the deleted scene is tombstoned, children apart',
      () async {
        const twoKitchens =
            'INT. KITCHEN - DAY\n\nOne.\n\nEXT. STREET - DAY\n\nMid.\n\nINT. KITCHEN - DAY\n\nTwo.';
        await reconcile(twoKitchens);
        final scenes = await liveScenes();
        final firstKitchen = scenes.first;
        final secondKitchen = scenes.last;
        await (database.update(
          database.ocptShotsTable,
        )).write(OcptShotsTableCompanion(sceneId: Value(secondKitchen.id)));
        final deleted = <String>[];

        final stamps = await seed();
        await service.reconcile(
          database: database,
          screenplayId: screenplayId,
          document: const FountainParser().parse(
            'INT. KITCHEN - DAY\n\nOne.\n\nEXT. STREET - DAY\n\nMid.',
          ),
          stamps: stamps,
          onScenesDeleted: (rows) async => deleted.addAll(rows.map((row) => row.id)),
          onScenesMerged: ({required sourceSceneId, required targetSceneId}) =>
              fail('a user save folds nothing'),
        );

        expect(deleted, [secondKitchen.id]);
        final live = await liveScenes();
        expect(live.map((row) => row.id), contains(firstKitchen.id));
        expect(live.map((row) => row.id), isNot(contains(secondKitchen.id)));
        expect(
          (await allScenes()).firstWhere((row) => row.id == secondKitchen.id).isDeleted,
          isTrue,
        );
        expect(
          (await database.select(database.ocptShotsTable).getSingle()).sceneId,
          secondKitchen.id,
          reason: 'the hook detaches children; nothing was re-pointed onto the kept scene',
        );
      },
    );

    test('are not folded when the text holds as many scenes under the heading', () async {
      // Two replicas each appended a different scene under one heading: both rows sit at the same
      // position, and each carries its own shot.
      const twice =
          'INT. HOUSE - DAY\n\nAction.\n\nEXT. STREET - DAY\n\nOne.\n\nEXT. STREET - DAY\n\nTwo.';
      await reconcile('INT. HOUSE - DAY\n\nAction.\n\nEXT. STREET - DAY\n\nOne.');
      final street = (await liveScenes()).last;
      await database
          .into(database.ocptScenesTable)
          .insert(
            OcptScenesTableCompanion.insert(
              id: 'zzz-other-street',
              screenplayId: screenplayId,
              position: street.position,
              heading: 'EXT. STREET - DAY',
              charStart: 0,
              charEnd: 1,
            ),
          );
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(
              id: 'shot-2',
              screenplayId: screenplayId,
              sceneId: const Value('zzz-other-street'),
              position: 1,
            ),
          );
      await (database.update(database.ocptShotsTable)..where((table) => table.id.equals('shot-1')))
          .write(OcptShotsTableCompanion(sceneId: Value(street.id)));

      await reconcile(twice, isIncomingMerge: true);

      expect(await liveScenes(), hasLength(3));
      final shots = {
        for (final shot in await database.select(database.ocptShotsTable).get())
          shot.id: shot.sceneId,
      };
      expect(shots, {'shot-1': street.id, 'shot-2': 'zzz-other-street'});
    });

    test('are left alone by the engine when nothing is wired to merge them', () async {
      await reconcile(text);
      await insertTwin();

      await reconcile(text, merging: false, isIncomingMerge: true);

      expect((await allScenes()).firstWhere((row) => row.id == 'zzz-twin').isDeleted, isFalse);
    });

    test('are folded the same way when the engine does it', () async {
      await reconcile(text);
      await insertTwin();

      await reconcile(text, isIncomingMerge: true);

      expect(await liveScenes(), hasLength(2));
    });
  });
}
