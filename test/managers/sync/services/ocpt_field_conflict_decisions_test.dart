// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of deciding a conflict about a column or a row.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_field_decisions_');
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

  Future<OcptSyncReplica> join(OcptSyncReplica from, String id) async {
    final copy = await from.copyTo(id, File('${tempDir.path}/$id.ocpt'));
    replicas.add(copy);
    await copy.sync(relay);

    return copy;
  }

  /// Get the replicas holding a shot whose framing was written apart by A and B, settled.
  Future<List<OcptSyncReplica>> conflicted({bool withThird = false}) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final all = [a, await join(a, 'device-b'), if (withThird) await join(a, 'device-c')];
    await all[0].setColumns('shots', 'shot-1', {'framing': 'from A'});
    await all[1].setColumns('shots', 'shot-1', {'framing': 'from B'});
    await settle(all);

    return all;
  }

  Future<String> conflictId(OcptSyncReplica replica) async =>
      (await replica.conflictsOf(OcptSyncConflictKind.fieldOverwritten)).single.id;

  test('keeping writes the decision alone, and settles the conflict everywhere', () async {
    final all = await conflicted();
    final id = await conflictId(all[0]);
    final value = await all[0].read('shots', 'shot-1', 'framing');
    final before = await all[0].database.select(all[0].database.ocptRowFieldVersionsTable).get();

    expect(await all[0].decide(id, OcptConflictChoice.keep), OcptConflictResolveOutcome.resolved);
    await settle(all);

    final after = await all[0].database.select(all[0].database.ocptRowFieldVersionsTable).get();
    expect(
      after.where((s) => s.targetTableName == 'shots').length,
      before.where((s) => s.targetTableName == 'shots').length,
    );
    for (final replica in all) {
      expect(await replica.read('shots', 'shot-1', 'framing'), value);
      final conflict = (await replica.fieldConflicts()).conflicts.single;
      expect(conflict.verdict.phase, OcptConflictPhase.resolved);
      expect(conflict.decisions.single.writeVersion, 0);
    }
    await expectSameConflicts(all);
  });

  test('taking the other writes the value that lost, on every replica', () async {
    final all = await conflicted();
    final conflict = (await all[0].fieldConflicts()).conflicts.single;
    final kept = conflict.currentValue;

    await all[1].decide(conflict.id, OcptConflictChoice.takeOther);
    await settle(all);

    for (final replica in all) {
      expect(await replica.read('shots', 'shot-1', 'framing'), conflict.loserValue);
      final seen = (await replica.fieldConflicts()).conflicts.single;
      expect(seen.verdict.phase, OcptConflictPhase.resolved);
      expect(seen.decisions.single.writeVersion, greaterThan(0));
    }
    expect(kept, isNot(conflict.loserValue));
    // The write is an ordinary one, made knowing the others: it raised nothing.
    expect(await all[0].conflicts(), hasLength(1));
  });

  test('editing writes what the person composed', () async {
    final all = await conflicted();
    await all[0].decide(
      await conflictId(all[0]),
      OcptConflictChoice.edit,
      editedValue: 'merged by hand',
    );
    await settle(all);

    for (final replica in all) {
      expect(await replica.read('shots', 'shot-1', 'framing'), 'merged by hand');
      expect((await replica.fieldConflicts()).conflicts.single.isOpen, isFalse);
    }
  });

  test('a decision made on a conflict that was decided since is refused', () async {
    final all = await conflicted();
    final id = await conflictId(all[0]);
    await all[0].decide(id, OcptConflictChoice.keep);
    await settle(all);

    expect(
      await all[1].decide(id, OcptConflictChoice.edit, editedValue: 'x', expectedStandingIds: []),
      OcptConflictResolveOutcome.changed,
    );
    expect(await all[1].read('shots', 'shot-1', 'framing'), isNot('x'));
  });

  for (final pullFirst in [false, true]) {
    for (final withThird in [false, true]) {
      test('two decisions made apart about one conflict reopen it and add no row '
          '(${pullFirst ? 'pull' : 'push'} first${withThird ? ', three devices' : ''}), '
          'and an informed decision closes it', () async {
        final all = await conflicted(withThird: withThird);
        final id = await conflictId(all[0]);
        await all[0].decide(id, OcptConflictChoice.takeOther);
        await all[1].decide(id, OcptConflictChoice.edit, editedValue: 'composed by B');
        for (var round = 0; round < 4; round++) {
          for (final replica in all) {
            if (pullFirst) {
              final pulled = await replica.changesetService.pullAndApply(
                database: replica.database,
                storage: relay,
                relayId: 'relay-1',
              );
              expect(pulled.status.isSuccess, isTrue);
            }
            await replica.sync(relay);
          }
        }

        final values = {for (final r in all) await r.read('shots', 'shot-1', 'framing')};
        expect(values, hasLength(1));
        for (final replica in all) {
          expect(await replica.conflicts(), hasLength(1), reason: replica.deviceId);
          final seen = (await replica.fieldConflicts()).conflicts.single;
          expect(seen.verdict.phase, OcptConflictPhase.reopened, reason: replica.deviceId);
          expect(seen.verdict.candidates, hasLength(2));
        }

        final informed = all.last;
        await informed.decide(
          id,
          OcptConflictChoice.edit,
          editedValue: 'final',
          expectedStandingIds: [
            for (final d in (await informed.fieldConflicts()).conflicts.single.verdict.standing)
              d.id,
          ],
        );
        await settle(all);

        for (final replica in all) {
          expect(await replica.read('shots', 'shot-1', 'framing'), 'final');
          expect(await replica.conflicts(), hasLength(1));
          expect((await replica.fieldConflicts()).conflicts.single.isOpen, isFalse);
        }
        await expectSameConflicts(all);
      });
    }
  }

  test('a short value is taken back from the journal as an ordinary write', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final b = await join(a, 'device-b');
    await a.setColumns('shots', 'shot-1', {'shot_size': 'WS'});
    await b.setColumns('shots', 'shot-1', {'shot_size': 'CU'});
    await settle([a, b]);

    final entry = (await a.fieldConflicts()).journal.single;
    expect(entry.isJournal, isTrue);
    await a.decide(entry.id, OcptConflictChoice.takeOther);
    await settle([a, b]);

    for (final replica in [a, b]) {
      expect(await replica.read('shots', 'shot-1', 'shot_size'), entry.loserValue);
      expect(await replica.conflicts(), hasLength(1));
    }
  });

  group('an edit that met a delete', () {
    Future<List<OcptSyncReplica>> deleted() async {
      final a = await OcptSyncReplica.first('device-a');
      replicas.add(a);
      await a.insertDay('day-1');
      await a.insertSlot('slot-1', 'day-1');
      await a.insertSlot('slot-2', 'day-1');
      await a.sync(relay);
      final b = await join(a, 'device-b');
      await a.deleteRowsTogether([
        ('shooting_days', 'day-1'),
        ('shooting_slots', 'slot-1'),
        ('shooting_slots', 'slot-2'),
      ]);
      await b.setColumns('shooting_slots', 'slot-2', {'notes': 'keep me'});
      await settle([a, b]);

      return [a, b];
    }

    test('restoring lifts every tombstone of the deletion, for both replicas', () async {
      final all = await deleted();
      final id = (await all[1].conflictsOf(OcptSyncConflictKind.editVersusDelete)).single.id;

      expect(
        await all[1].decide(id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      await settle(all);

      for (final replica in all) {
        expect(await replica.read('shooting_slots', 'slot-2', 'is_deleted'), 0);
        expect(await replica.read('shooting_slots', 'slot-1', 'is_deleted'), 0);
        expect(await replica.read('shooting_days', 'day-1', 'is_deleted'), 0);
        expect(await replica.read('shooting_slots', 'slot-2', 'notes'), 'keep me');
        expect((await replica.fieldConflicts()).conflicts.single.isOpen, isFalse);
        expect(await replica.conflicts(), hasLength(1));
      }
    });

    test('leaving it deleted writes only the decision', () async {
      final all = await deleted();
      final id = (await all[1].conflictsOf(OcptSyncConflictKind.editVersusDelete)).single.id;
      await all[1].decide(id, OcptConflictChoice.leaveDeleted);
      await settle(all);

      for (final replica in all) {
        expect(await replica.read('shooting_slots', 'slot-2', 'is_deleted'), 1);
        final conflict = (await replica.fieldConflicts()).conflicts.single;
        expect(conflict.isOpen, isFalse);
        expect(conflict.decisions.single.writeVersion, 0);
      }
    });

    test('a restore and a leave decided apart reopen the one conflict', () async {
      final all = await deleted();
      final id = (await all[1].conflictsOf(OcptSyncConflictKind.editVersusDelete)).single.id;
      await all[0].decide(id, OcptConflictChoice.leaveDeleted);
      await all[1].decide(id, OcptConflictChoice.restore);
      await settle(all);

      for (final replica in all) {
        expect(await replica.conflicts(), hasLength(1));
        expect(
          (await replica.fieldConflicts()).conflicts.single.verdict.phase,
          OcptConflictPhase.reopened,
        );
      }
    });

    test('a row whose parent another deletion took cannot be restored alone', () async {
      final a = await OcptSyncReplica.first('device-a');
      replicas.add(a);
      await a.insertDay('day-1');
      await a.insertSlot('slot-1', 'day-1');
      await a.sync(relay);
      final b = await join(a, 'device-b');
      // The day goes first, then the slot alone, in another tick.
      await a.deleteRow('shooting_days', 'day-1');
      await a.deleteRow('shooting_slots', 'slot-1');
      await b.setColumns('shooting_slots', 'slot-1', {'notes': 'keep me'});
      await settle([a, b]);

      final id = (await b.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single.id;
      expect(
        await b.decide(id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.parentStillDeleted,
      );
      expect(await b.read('shooting_slots', 'slot-1', 'is_deleted'), 1);
      expect((await b.fieldConflicts()).conflicts.single.isOpen, isTrue);
    });
  });

  test(
    'the display rules hide a decided conflict after thirty days, and an old journal entry',
    () async {
      final all = await conflicted();
      final id = await conflictId(all[0]);
      final later = DateTime.now().add(const Duration(days: 40));

      expect((await all[0].fieldConflicts(now: later)).conflicts, hasLength(1));
      await all[0].decide(id, OcptConflictChoice.keep);

      expect((await all[0].fieldConflicts()).conflicts, hasLength(1));
      expect((await all[0].fieldConflicts(now: later)).conflicts, isEmpty);
      expect(await all[0].conflicts(), hasLength(1));
    },
  );
}
