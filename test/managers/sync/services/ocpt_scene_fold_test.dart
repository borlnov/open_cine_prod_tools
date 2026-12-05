// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_fold_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_scene_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// The heading of the scene the replicas write.
const _heading = 'INT. HOUSE - DAY';

/// Run the scenarios of the rows written under a scene another replica folded away.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_scene_folds_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  Future<List<OcptSyncReplica>> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.sync(relay);
    final copy = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(copy);
    await copy.sync(relay);

    return [a, copy];
  }

  Future<void> insertShot(OcptSyncReplica replica, String id, String? sceneId) => replica.insertRow(
    replica.database.ocptShotsTable,
    id,
    OcptShotsTableCompanion.insert(
      id: id,
      screenplayId: ocptSyncReplicaScreenplayId,
      position: 0,
      sceneId: Value(sceneId),
    ),
  );

  Future<String?> sceneOfShot(OcptSyncReplica replica, String id) async =>
      (await replica.read('shots', id, 'scene_id')) as String?;

  Future<int> foldCount(OcptSyncReplica replica) async =>
      (await replica.database.customSelect('SELECT COUNT(*) AS n FROM scene_folds').getSingle())
          .read<int>('n');

  test('a shot written under a scene the other replica folded follows the survivor', () async {
    final all = await shared();
    String idOf(String text) => ocptDeterministicSceneId(
      screenplayId: ocptSyncReplicaScreenplayId,
      fountainText: text,
      headingIndex: 0,
    );
    // Texts whose scene of the heading gets, on A, the lower id: A's scene survives the fold.
    var counter = 0;
    String textFor(String who, int n) => '$_heading\n\nAction by $who $n.\n';
    while (idOf(textFor('A', counter)).compareTo(idOf(textFor('B', counter))) >= 0) {
      counter++;
    }
    final aScene = idOf(textFor('A', counter));
    final bScene = idOf(textFor('B', counter));

    await all[1].save(textFor('B', counter));
    await all[1].sync(relay);
    await all[0].save(textFor('A', counter));
    await all[0].sync(relay);
    expect(await foldCount(all[0]), 1, reason: 'A folded the two scenes of one heading');
    expect(await all[0].liveSceneIds(), {_heading: aScene});

    // B has not read the fold: it writes a shot under its own scene.
    await insertShot(all[1], 'late-shot', bScene);
    await settle(all);

    for (final replica in all) {
      expect(await sceneOfShot(replica, 'late-shot'), aScene, reason: replica.deviceId);
      expect(await foldCount(replica), 1);
    }
    // The two texts conflict, which is the text's own matter: nothing about the moved shot does.
    for (final replica in all) {
      expect(await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete), isEmpty);
      expect(await replica.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
    }
    final sent = await relayChangesetCount(relay);
    await settle(all);
    expect(await relayChangesetCount(relay), sent, reason: 'quiet once settled');
  });

  test('two identical headings: deleting one moves nothing, ever', () async {
    final all = await shared();
    await all[0].save('$_heading\n\nFirst.\n\n$_heading\n\nSecond.\n');
    await settle(all);
    final scenes = await all[0].liveScenes();
    expect(scenes, hasLength(2));
    await insertShot(all[0], 'shot-1', scenes[0].$1);
    await insertShot(all[0], 'shot-2', scenes[1].$1);
    await settle(all);

    await all[0].save('$_heading\n\nFirst.\n');
    await settle(all);

    expect(await foldCount(all[0]), 0);
    expect(await foldCount(all[1]), 0);
    for (final replica in all) {
      expect(await sceneOfShot(replica, 'shot-1'), scenes[0].$1, reason: 'the kept scene');
      expect(await sceneOfShot(replica, 'shot-2'), isNull, reason: 'detached, not moved');
    }
  });

  test('a shot written under a scene another replica cut from the text is detached', () async {
    final all = await shared();
    await all[0].save('$_heading\n\nFirst.\n\nINT. GARDEN - DAY\n\nSecond.\n');
    await settle(all);
    final garden = (await all[0].liveSceneIds())['INT. GARDEN - DAY']!;

    await all[0].save('$_heading\n\nFirst.\n');
    await insertShot(all[1], 'late-shot', garden);
    await settle(all);

    expect(await foldCount(all[0]), 0);
    for (final replica in all) {
      expect(await sceneOfShot(replica, 'late-shot'), isNull, reason: replica.deviceId);
    }
  });

  test('a scene that is live again is no longer followed', () async {
    final all = await shared();
    String idOf(String text) => ocptDeterministicSceneId(
      screenplayId: ocptSyncReplicaScreenplayId,
      fountainText: text,
      headingIndex: 0,
    );
    var counter = 0;
    String textFor(String who, int n) => '$_heading\n\nAction by $who $n.\n';
    while (idOf(textFor('A', counter)).compareTo(idOf(textFor('B', counter))) >= 0) {
      counter++;
    }
    final bScene = idOf(textFor('B', counter));

    await all[1].save(textFor('B', counter));
    await all[1].sync(relay);
    await all[0].save(textFor('A', counter));
    await settle(all);
    expect(await foldCount(all[0]), 1);

    // The folded scene comes back to life (a restore) and somebody writes under it.
    final replica = all[0];
    await replica.setColumns('scenes', bScene, {'is_deleted': 0});
    await insertShot(replica, 'shot-under-revived', bScene);
    final stamps = await OcptRowStampService.seed(
      database: replica.database,
      deviceId: replica.deviceId,
    );
    await replica.database.transaction(
      () => OcptSceneFoldOps.followFolds(database: replica.database, stamps: stamps),
    );

    expect(await sceneOfShot(replica, 'shot-under-revived'), bScene);
  });

  test('a shot under a folded scene whose survivor was deleted is detached', () async {
    final all = await shared();
    String idOf(String text) => ocptDeterministicSceneId(
      screenplayId: ocptSyncReplicaScreenplayId,
      fountainText: text,
      headingIndex: 0,
    );
    var counter = 0;
    String textFor(String who, int n) => '$_heading\n\nAction by $who $n.\n';
    while (idOf(textFor('A', counter)).compareTo(idOf(textFor('B', counter))) >= 0) {
      counter++;
    }
    final bScene = idOf(textFor('B', counter));

    await all[1].save(textFor('B', counter));
    await all[1].sync(relay);
    await all[0].save(textFor('A', counter));
    await settle(all);
    expect(await foldCount(all[0]), 1);

    // A cuts the survivor from the text while B writes a shot under the scene it folded away.
    await all[0].save('Only an action.\n');
    await insertShot(all[1], 'orphan-shot', bScene);
    await settle(all);

    for (final replica in all) {
      expect(await sceneOfShot(replica, 'orphan-shot'), isNull, reason: replica.deviceId);
    }
  });

  test('a note typed on a scene meanwhile folded away is kept or told, never lost', () async {
    final all = await shared();
    String idOf(String text) => ocptDeterministicSceneId(
      screenplayId: ocptSyncReplicaScreenplayId,
      fountainText: text,
      headingIndex: 0,
    );
    var counter = 0;
    String textFor(String who, int n) => '$_heading\n\nAction by $who $n.\n';
    while (idOf(textFor('A', counter)).compareTo(idOf(textFor('B', counter))) >= 0) {
      counter++;
    }
    final aScene = idOf(textFor('A', counter));
    final bScene = idOf(textFor('B', counter));

    await all[1].save(textFor('B', counter));
    await all[1].insertRow(
      all[1].database.ocptSceneBreakdownsTable,
      'bd-b',
      OcptSceneBreakdownsTableCompanion.insert(
        id: 'bd-b',
        sceneId: bScene,
        notes: const Value('B first'),
      ),
    );
    await all[1].sync(relay);
    await all[0].save(textFor('A', counter));
    await all[0].insertRow(
      all[0].database.ocptSceneBreakdownsTable,
      'bd-a',
      OcptSceneBreakdownsTableCompanion.insert(
        id: 'bd-a',
        sceneId: aScene,
        notes: const Value('A first'),
      ),
    );
    // A is far ahead on the clock, so what its engine writes outranks what B types.
    for (var i = 0; i < 30; i++) {
      await all[0].insertPerson('person-$i');
    }
    // A reads B's scene: it folds it, merging the two notes, while B types on.
    await all[0].sync(relay);
    expect(await foldCount(all[0]), 1);
    await all[1].setColumns('scene_breakdowns', 'bd-b', {'notes': 'B typed meanwhile'});
    await settle(all);

    for (final replica in all) {
      final live = await replica.database
          .customSelect('SELECT notes FROM scene_breakdowns WHERE is_deleted = 0')
          .get();
      final told = (await replica.conflicts()).map((row) => '${row.winnerText}${row.loserText}');
      final everything = [...live.map((row) => row.read<String>('notes')), ...told].join('\n');
      expect(everything, contains('B typed meanwhile'), reason: replica.deviceId);
      expect(everything, contains('A first'), reason: replica.deviceId);
    }
  });

  test('a conflict about folded notes names who typed them, not the replica that folded', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    final c = await a.copyTo('device-c', File('${tempDir.path}/c.ocpt'));
    replicas.add(c);
    String idOf(String text) => ocptDeterministicSceneId(
      screenplayId: ocptSyncReplicaScreenplayId,
      fountainText: text,
      headingIndex: 0,
    );
    var counter = 0;
    String textFor(String who, int n) => '$_heading\n\nAction by $who $n.\n';
    while (idOf(textFor('A', counter)).compareTo(idOf(textFor('B', counter))) >= 0) {
      counter++;
    }
    final aScene = idOf(textFor('A', counter));
    final bScene = idOf(textFor('B', counter));

    // A and B only push what they wrote: the third replica is the one that folds the two scenes.
    Future<void> push(OcptSyncReplica replica) async {
      final pushed = await replica.changesetService.pushLocalEdits(
        database: replica.database,
        storage: relay,
        relayId: 'relay-1',
        deviceId: replica.deviceId,
      );
      expect(pushed.status.isSuccess, isTrue);
    }

    await a.save(textFor('A', counter));
    await a.insertRow(
      a.database.ocptSceneBreakdownsTable,
      'bd-a',
      OcptSceneBreakdownsTableCompanion.insert(
        id: 'bd-a',
        sceneId: aScene,
        notes: const Value('A first'),
      ),
    );
    await push(a);
    await b.save(textFor('B', counter));
    await b.insertRow(
      b.database.ocptSceneBreakdownsTable,
      'bd-b',
      OcptSceneBreakdownsTableCompanion.insert(
        id: 'bd-b',
        sceneId: bScene,
        notes: const Value('B first'),
      ),
    );
    await push(b);
    await c.sync(relay);
    expect(await foldCount(c), 1);

    await b.setColumns('scene_breakdowns', 'bd-b', {'notes': 'B typed meanwhile'});
    await push(b);
    await c.sync(relay);

    final told = [
      for (final row in await c.conflicts())
        if (row.targetTableName == 'scene_breakdowns') row,
    ];
    expect(told, isNotEmpty);
    for (final row in told) {
      expect({row.winnerDeviceId, row.loserDeviceId}, isNot(contains('device-c')));
    }
  });
}
