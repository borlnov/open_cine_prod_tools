// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the detection of two writes of one column made without knowing of each other.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_field_conflicts_');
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

  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 3; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  test('two long texts written apart converge, and the one that lost is a conflict', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'framing': 'wide from A'});
    await b.setColumns('shots', 'shot-1', {'framing': 'close from B'});
    await settle([a, b]);

    expect(await a.read('shots', 'shot-1', 'framing'), await b.read('shots', 'shot-1', 'framing'));
    final conflicts = await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(conflicts, hasLength(1));
    final conflict = conflicts.single;
    expect(conflict.targetTableName, 'shots');
    expect(conflict.rowId, 'shot-1');
    expect(conflict.columnName, 'framing');
    final kept = await a.read('shots', 'shot-1', 'framing');
    expect(a.winnerValue(conflict), kept);
    expect(a.loserValue(conflict), kept == 'wide from A' ? 'close from B' : 'wide from A');
    await expectSameConflicts([a, b]);
  });

  test('a short value written apart is told in the journal, not as a conflict', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'shot_size': 'WS'});
    await b.setColumns('shots', 'shot-1', {'shot_size': 'CU'});
    await settle([a, b]);

    expect(await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
    final journal = await a.conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'shotSize');
    await expectSameConflicts([a, b]);
  });

  test('an edit made knowing the other one is no conflict', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'framing': 'wide from A'});
    await settle([a, b]);
    await b.setColumns('shots', 'shot-1', {'framing': 'close from B'});
    await settle([a, b]);

    expect(await a.conflicts(), isEmpty);
    expect(await b.conflicts(), isEmpty);
    expect(await a.read('shots', 'shot-1', 'framing'), 'close from B');
  });

  test('equal values written apart are no conflict', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'framing': 'same'});
    await b.setColumns('shots', 'shot-1', {'framing': 'same'});
    await settle([a, b]);

    expect(await a.conflicts(), isEmpty);
    expect(await b.conflicts(), isEmpty);
  });

  test('nothing is detected on a column the policy ignores', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'sort_key': 'a'});
    await b.setColumns('shots', 'shot-1', {'sort_key': 'b'});
    await settle([a, b]);

    expect(await a.conflicts(), isEmpty);
    expect(await b.conflicts(), isEmpty);
    expect(
      await a.read('shots', 'shot-1', 'sort_key'),
      await b.read('shots', 'shot-1', 'sort_key'),
    );
  });

  test('the replica that edited before seeing the other, and pushed after, detects it at its '
      'pull', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'framing': 'wide from A'});
    await b.setColumns('shots', 'shot-1', {'framing': 'close from B'});
    // B pushes first; A only pulls (a relay ping), and detects it there.
    await b.sync(relay);
    final pulled = await a.changesetService.pullAndApply(
      database: a.database,
      storage: relay,
      relayId: 'relay-1',
    );
    expect(pulled.status.isSuccess, isTrue);
    expect(await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten), hasLength(1));

    // Then it pushes, saying it has seen B's edit: B detects nothing of its own and receives the
    // conflict instead.
    await settle([a, b]);
    expect(await b.conflictsOf(OcptSyncConflictKind.fieldOverwritten), hasLength(1));
    await expectSameConflicts([a, b]);
  });

  test('a replayed changeset raises nothing, and a settled project stays quiet', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'framing': 'wide from A'});
    await b.setColumns('shots', 'shot-1', {'framing': 'close from B'});
    await settle([a, b]);
    final count = await relayChangesetCount(relay);
    final summary = await a.conflictSummary();

    await settle([a, b]);
    expect(await relayChangesetCount(relay), count);
    // Pull everything again from the start, as a second relay would deliver it.
    final other = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay'));
    await a.sync(other, relayId: 'relay-2');
    await b.sync(other, relayId: 'relay-2');
    await settle([a, b]);

    expect(await a.conflictSummary(), summary);
    expect(await b.conflictSummary(), summary);
  });
}
