// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_pending_edits_registry.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the edits a person is typing when another replica's changeset arrives.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_pending_flush_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  /// Two replicas holding the same shot.
  Future<(OcptSyncReplica, OcptSyncReplica)> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return (a, b);
  }

  test('a pending long text written before the peer is applied meets it as a conflict', () async {
    final (a, b) = await shared();
    await b.setColumns('shots', 'shot-1', {'framing': 'text of B, which is long'});
    await b.sync(relay);

    // What A's person is typing, written by the flush that runs before the changeset applies.
    var flushes = 0;
    await a.sync(
      relay,
      beforeApply: () async {
        flushes++;
        if (flushes == 1) {
          await a.setColumns('shots', 'shot-1', {'framing': 'text typed on A, also long'});
        }
      },
    );
    await a.sync(relay);
    await b.sync(relay);

    expect(flushes, greaterThan(0));
    final texts = {
      await a.read('shots', 'shot-1', 'framing'),
      for (final conflict in await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten))
        a.loserValue(conflict),
    };
    expect(texts, containsAll(['text of B, which is long', 'text typed on A, also long']));
    expect(await a.read('shots', 'shot-1', 'framing'), await b.read('shots', 'shot-1', 'framing'));
  });

  test('a short value flushed before the peer is applied is told in the journal', () async {
    final (a, b) = await shared();
    await b.setColumns('shots', 'shot-1', {'shot_size': 'CU'});
    await b.sync(relay);

    var isWritten = false;
    await a.sync(
      relay,
      beforeApply: () async {
        if (!isWritten) {
          isWritten = true;
          await a.setColumns('shots', 'shot-1', {'shot_size': 'WS'});
        }
      },
    );
    await a.sync(relay);
    await b.sync(relay);

    expect(await a.conflictsOf(OcptSyncConflictKind.fieldJournal), hasLength(1));
    expect(
      await a.read('shots', 'shot-1', 'shot_size'),
      await b.read('shots', 'shot-1', 'shot_size'),
    );
  });

  test('nothing is flushed when a pull applies nothing', () async {
    final (a, _) = await shared();
    var flushes = 0;
    await a.sync(relay, beforeApply: () async => flushes++);

    expect(flushes, 0);
  });

  group('OcptPendingEditsRegistry', () {
    test('a flusher that throws or never answers does not stop the others', () async {
      final registry = OcptPendingEditsRegistry();
      var isFlushed = false;
      registry.register(() async => throw StateError('write failed'));
      registry.register(() async => isFlushed = true);

      await registry.flushAll();

      expect(isFlushed, isTrue);
    });

    test('an unregistered flusher is no longer asked', () async {
      final registry = OcptPendingEditsRegistry();
      var calls = 0;
      final unregister = registry.register(() async => calls++);
      await registry.flushAll();
      unregister();
      await registry.flushAll();

      expect(calls, 1);
      expect(registry.hasFlushers, isFalse);
    });
  });
}
