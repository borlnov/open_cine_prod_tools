// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_knowledge_ops.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of an edit meeting a delete: what is recorded, who records it, and what bringing
/// the row back or leaving it deleted writes.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_field_rows_');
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

  Future<List<OcptSyncReplica>> shared(Future<void> Function(OcptSyncReplica) seed) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await seed(a);
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return [a, b];
  }

  Future<String> cardOf(OcptSyncReplica replica) async =>
      (await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single.id;

  test(
    'the replica that receives the other write second records the card, whichever it is',
    () async {
      final all = await shared((a) => a.insertShot('shot-1'));
      final (a, b) = (all[0], all[1]);
      await a.deleteRow('shots', 'shot-1');
      await b.setColumns('shots', 'shot-1', {'framing': 'wide'});
      await b.sync(relay);
      final pulled = await a.changesetService.pullAndApply(
        database: a.database,
        storage: relay,
        relayId: 'relay-1',
      );

      expect(pulled.status.isSuccess, isTrue);
      expect(await a.conflictsOf(OcptSyncConflictKind.editVersusDelete), hasLength(1));
      await settle(all);
      expect(await a.conflictsOf(OcptSyncConflictKind.editVersusDelete), hasLength(1));
      expect(await b.conflictsOf(OcptSyncConflictKind.editVersusDelete), hasLength(1));
    },
  );

  test('a delete that both replicas made is no card', () async {
    final all = await shared((a) => a.insertShot('shot-1'));
    await all[1].setColumns('shots', 'shot-1', {'framing': 'wide'});
    await all[0].deleteRow('shots', 'shot-1');
    await all[1].deleteRow('shots', 'shot-1');
    await settle(all);

    expect(await all[0].conflicts(), isEmpty);
    expect(await all[1].conflicts(), isEmpty);
  });

  test('another device that edited the deleted row is a card of its own', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    final c = await a.copyTo('device-c', File('${tempDir.path}/c.ocpt'));
    replicas.addAll([b, c]);
    await b.sync(relay);
    await c.sync(relay);
    await a.deleteRow('shots', 'shot-1');
    await b.setColumns('shots', 'shot-1', {'framing': 'from B'});
    await c.setColumns('shots', 'shot-1', {'notes': 'from C'});
    await settle([a, b, c]);

    for (final replica in [a, b, c]) {
      expect(await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete), hasLength(2));
    }
  });

  group('leaving a row deleted', () {
    Future<List<OcptSyncReplica>> deleted() async {
      final all = await shared((a) async {
        await a.insertDay('day-1');
        await a.insertSlot('slot-1', 'day-1');
        await a.insertSlot('slot-2', 'day-1');
      });
      await all[0].deleteRowsTogether([
        ('shooting_days', 'day-1'),
        ('shooting_slots', 'slot-1'),
        ('shooting_slots', 'slot-2'),
      ]);
      await all[1].setColumns('shooting_slots', 'slot-2', {'notes': 'keep me'});
      await settle(all);

      return all;
    }

    test(
      'never deletes live work: a row somebody else brought back is answered as changed',
      () async {
        final all = await deleted();
        final id = await cardOf(all[1]);
        // Another way back than a decision: the row is un-deleted by hand.
        await all[0].setColumns('shooting_slots', 'slot-2', {'is_deleted': 0});
        await settle(all);

        expect(
          await all[1].decide(id, OcptConflictChoice.leaveDeleted),
          OcptConflictResolveOutcome.changed,
        );
        expect(await all[1].read('shooting_slots', 'slot-2', 'is_deleted'), 0);
      },
    );

    test('over a restore that lifted several rows puts back exactly that set', () async {
      final all = await deleted();
      final id = await cardOf(all[1]);
      await all[1].decide(id, OcptConflictChoice.restore);
      await settle(all);
      // The restore is complete everywhere, and something else is deleted meanwhile.
      await all[0].deleteRow('shooting_slots', 'slot-1');
      await settle(all);

      expect(
        await all[0].decide(id, OcptConflictChoice.leaveDeleted),
        OcptConflictResolveOutcome.resolved,
      );
      await settle(all);

      for (final replica in all) {
        expect(await replica.read('shooting_slots', 'slot-2', 'is_deleted'), 1);
        expect(await replica.read('shooting_days', 'day-1', 'is_deleted'), 1);
        expect(await replica.read('shooting_slots', 'slot-1', 'is_deleted'), 1);
      }
    });
  });

  group('restoring', () {
    test('brings back the edit the card shows, where the row no longer holds it', () async {
      final all = await shared((a) => a.insertShot('shot-1'));
      // A wrote the column more recently than B did, then deleted the row.
      await all[0].setColumns('shots', 'shot-1', {'notes': 'from A'});
      await all[0].setColumns('shots', 'shot-1', {'notes': 'from A again'});
      await all[0].deleteRow('shots', 'shot-1');
      await all[1].setColumns('shots', 'shot-1', {'notes': 'from B'});
      await settle(all);
      expect(await all[1].read('shots', 'shot-1', 'notes'), 'from A again');

      final id = await cardOf(all[1]);
      await all[1].decide(id, OcptConflictChoice.restore);
      await settle(all);

      for (final replica in all) {
        expect(await replica.read('shots', 'shot-1', 'is_deleted'), 0);
        expect(await replica.read('shots', 'shot-1', 'notes'), 'from B');
      }
    });

    test('waits only for what the row belongs to, not for a lookup that is deleted', () async {
      final all = await shared((a) async {
        await a.insertDay('day-1');
        await a.insertLocation('loc-1');
        await a.insertSlot('slot-1', 'day-1');
        await a.setColumns('shooting_slots', 'slot-1', {'location_id': 'loc-1'});
      });
      await all[0].deleteRow('shooting_slots', 'slot-1');
      await all[0].deleteRow('locations', 'loc-1');
      await all[1].setColumns('shooting_slots', 'slot-1', {'notes': 'keep me'});
      await settle(all);

      final id = await cardOf(all[1]);
      expect(
        await all[1].decide(id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      expect(await all[1].read('shooting_slots', 'slot-1', 'is_deleted'), 0);
    });

    test('refuses a value that names a deleted row', () async {
      final all = await shared((a) async {
        await a.insertDay('day-1');
        await a.insertLocation('loc-1');
        await a.insertLocation('loc-2');
        await a.insertSlot('slot-1', 'day-1');
      });
      await all[0].setColumns('shooting_slots', 'slot-1', {'location_id': 'loc-1'});
      await all[1].setColumns('shooting_slots', 'slot-1', {'location_id': 'loc-2'});
      await settle(all);
      await all[0].deleteRow('locations', 'loc-1');
      await all[0].deleteRow('locations', 'loc-2');
      await settle(all);

      final entry = (await all[0].fieldConflicts()).journal.single;
      expect(
        await all[0].decide(entry.id, OcptConflictChoice.takeOther),
        OcptConflictResolveOutcome.referenceDeleted,
      );
      expect(await all[0].read('shooting_slots', 'slot-1', 'location_id'), entry.currentValue);
    });
  });

  group('knowledge', () {
    test('a changeset that does not say where it starts records each version it carries', () async {
      final a = await OcptSyncReplica.first('device-a');
      replicas.add(a);
      await a.insertShot('shot-1');
      OcptFieldStamp stamp(int version) => OcptFieldStamp(
        tableName: 'shots',
        rowId: 'shot-1',
        columnName: 'framing',
        value: 'v$version',
        version: version,
        deviceId: 'device-z',
      );
      final changeset = OcptChangeset(fieldStamps: [stamp(5), stamp(9)], knowledge: const {});

      final applied = await a.changesetService.mergeService.applyChangeset(
        fileDatabase: a.database,
        changeset: changeset,
      );
      expect(applied.status.isSuccess, isTrue);
      final coverage = (await OcptKnowledgeOps.load(a.database))['device-z']!;

      expect(coverage.contains(5), isTrue);
      expect(coverage.contains(9), isTrue);
      expect(coverage.contains(7), isFalse);
    });

    test('a malformed note of what the writer saw reads as unknown and the stamps still apply', () {
      final changeset = OcptChangeset.fromJson({
        'format': 2,
        'fieldStamps': const <dynamic>[],
        'knowledge': 'not a map',
        'since': 'x',
        'quiet': {'a': 1},
      });

      expect(changeset.knowledge, isNull);
      expect(changeset.sinceVersion, isNull);
      expect(changeset.quietTicks, isEmpty);
    });
  });

  test('a restore that writes nothing marks no tick, so the next edit is not silenced', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertProjectInfo();
    await a.insertShot('shot-1');
    final version = await a.createVersion('now');

    expect(await a.restoreVersion(version), OcptProjectRestoreStatus.ok);

    expect(await a.database.select(a.database.ocptSyncQuietTicksTable).get(), isEmpty);
  });
}
