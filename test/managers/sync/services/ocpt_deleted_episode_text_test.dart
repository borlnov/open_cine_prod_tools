// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the scenarios of a text typed in an episode a peer deletes.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_deleted_episode_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<List<OcptSyncReplica>> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.save('INT. HOUSE - DAY\n\nFirst.\n');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return [a, b];
  }

  for (final (name, typed) in const [
    ('pure dialogue', 'INT. HOUSE - DAY\n\nFirst.\n\nANNE\nA line only typed here.\n'),
    ('new scenes', 'INT. HOUSE - DAY\n\nFirst.\n\nINT. GARDEN - DAY\n\nTyped here only.\n'),
  ]) {
    test('a text typed ($name) in an episode a peer deletes is kept, and told on a ping', () async {
      final all = await shared();
      await all[0].deleteRow('screenplays', ocptSyncReplicaScreenplayId);
      await all[0].sync(relay);
      await all[1].save(typed);

      // Only a pull: nothing of the typed text was pushed, nor sealed, yet.
      final pulled = await all[1].changesetService.pullAndApply(
        database: all[1].database,
        storage: relay,
        relayId: 'relay-1',
      );

      expect(pulled.status.isSuccess, isTrue);
      final cards = await all[1].conflictsOf(OcptSyncConflictKind.editVersusDelete);
      expect(cards, hasLength(1));
      expect(cards.single.targetTableName, 'screenplays');
      for (var round = 0; round < 3; round++) {
        await all[1].sync(relay);
        await all[0].sync(relay);
      }
      expect(await all[0].conflictsOf(OcptSyncConflictKind.editVersusDelete), hasLength(1));

      await all[0].decide(cards.single.id, OcptConflictChoice.restore);
      for (var round = 0; round < 3; round++) {
        await all[0].sync(relay);
        await all[1].sync(relay);
      }
      for (final replica in all) {
        expect(await replica.text(), typed, reason: replica.deviceId);
      }
    });
  }

  test(
    'a text pushed first and an episode deleted apart tell the same card, and keep the text',
    () async {
      final all = await shared();
      const typed = 'INT. HOUSE - DAY\n\nFirst.\n\nANNE\nPushed first.\n';
      await all[1].save(typed);
      await all[1].sync(relay);
      await all[0].deleteRow('screenplays', ocptSyncReplicaScreenplayId);
      for (var round = 0; round < 3; round++) {
        await all[0].sync(relay);
        await all[1].sync(relay);
      }

      final cards = await all[0].conflictsOf(OcptSyncConflictKind.editVersusDelete);
      expect(cards, hasLength(1));
      await all[0].decide(cards.single.id, OcptConflictChoice.restore);
      for (var round = 0; round < 3; round++) {
        await all[0].sync(relay);
        await all[1].sync(relay);
      }
      for (final replica in all) {
        expect(await replica.text(), typed, reason: replica.deviceId);
      }
    },
  );
}
