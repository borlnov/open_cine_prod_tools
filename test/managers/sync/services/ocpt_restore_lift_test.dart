// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of bringing a deleted row back, and of leaving it deleted: which rows go with it,
/// and what the decision records of what it replaces.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_restore_lift_');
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

  /// Build A and B over a project whose empty version was cut before [seed] filled it.
  Future<(OcptSyncReplica, OcptSyncReplica, String)> shared(
    Future<void> Function(OcptSyncReplica) seed,
  ) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertProjectInfo();
    final empty = await a.createVersion('empty');
    await seed(a);
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return (a, b, empty);
  }

  Future<void> seedShots(OcptSyncReplica a) async {
    for (var i = 1; i <= 5; i++) {
      await a.insertShot('shot-$i');
    }
  }

  Future<void> expectLive(List<OcptSyncReplica> all, Map<(String, String), bool> expected) async {
    for (final replica in all) {
      for (final entry in expected.entries) {
        expect(
          await replica.read(entry.key.$1, entry.key.$2, 'is_deleted'),
          entry.value ? 0 : 1,
          reason: '${replica.deviceId} ${entry.key}',
        );
      }
    }
  }

  group('a card that comes from a version restore', () {
    test('lifts the row only, and leaving it deleted puts back only that row', () async {
      final (a, b, empty) = await shared(seedShots);
      await b.setColumns('shots', 'shot-1', {'framing': 'wide from B'});
      expect(await a.restoreVersion(empty), OcptProjectRestoreStatus.ok);
      await settle([a, b]);

      for (final replica in [a, b]) {
        final cards = await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete);
        expect(cards, hasLength(1), reason: replica.deviceId);
        expect(cards.single.rowId, 'shot-1');
        expect(cards.single.isFromRestore, isTrue, reason: replica.deviceId);
      }
      final card = (await a.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single;
      expect(
        await a.decide(card.id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      await settle([a, b]);

      await expectLive(
        [a, b],
        {('shots', 'shot-1'): true, for (var i = 2; i <= 5; i++) ('shots', 'shot-$i'): false},
      );
      expect(await a.read('shots', 'shot-1', 'framing'), 'wide from B');

      expect(
        await b.decide(card.id, OcptConflictChoice.leaveDeleted),
        OcptConflictResolveOutcome.resolved,
      );
      await settle([a, b]);
      await expectLive([a, b], {for (var i = 1; i <= 5; i++) ('shots', 'shot-$i'): false});
    });

    test(
      'lifts the rows it belongs to and the rows that belong to it, of the same tick only',
      () async {
        final (a, b, empty) = await shared((a) async {
          await a.insertDay('day-1');
          await a.insertSlot('slot-1', 'day-1');
          await a.insertSlot('slot-2', 'day-1');
          await a.insertShot('shot-9');
        });
        await b.setColumns('shooting_slots', 'slot-2', {'notes': 'bring the dolly'});
        expect(await a.restoreVersion(empty), OcptProjectRestoreStatus.ok);
        await settle([a, b]);
        final slotCard = (await a.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single;
        expect(slotCard.rowId, 'slot-2');

        expect(
          await a.decide(slotCard.id, OcptConflictChoice.restore),
          OcptConflictResolveOutcome.resolved,
        );
        await settle([a, b]);

        await expectLive(
          [a, b],
          {
            ('shooting_days', 'day-1'): true,
            ('shooting_slots', 'slot-2'): true,
            ('shooting_slots', 'slot-1'): false,
            ('shots', 'shot-9'): false,
          },
        );
      },
    );

    test('lifts the rows that belong to the row, not the unrelated ones', () async {
      final (a, b, empty) = await shared((a) async {
        await a.insertDay('day-1');
        await a.insertSlot('slot-1', 'day-1');
        await a.insertSlot('slot-2', 'day-1');
        await a.insertShot('shot-9');
      });
      await b.setColumns('shooting_days', 'day-1', {'notes': 'rain expected'});
      expect(await a.restoreVersion(empty), OcptProjectRestoreStatus.ok);
      await settle([a, b]);
      final dayCard = (await a.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single;
      expect(dayCard.rowId, 'day-1');

      expect(
        await a.decide(dayCard.id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      await settle([a, b]);

      await expectLive(
        [a, b],
        {
          ('shooting_days', 'day-1'): true,
          ('shooting_slots', 'slot-1'): true,
          ('shooting_slots', 'slot-2'): true,
          ('shots', 'shot-9'): false,
        },
      );
    });
  });

  group('deciding a card about a row deleted by a person', () {
    test('an ordinary deletion lifts every row of its own tick', () async {
      final (a, b, _) = await shared((a) async {
        await a.insertDay('day-1');
        await a.insertSlot('slot-1', 'day-1');
        await a.insertSlot('slot-2', 'day-1');
      });
      await a.deleteRowsTogether([
        ('shooting_days', 'day-1'),
        ('shooting_slots', 'slot-1'),
        ('shooting_slots', 'slot-2'),
      ]);
      await b.setColumns('shooting_slots', 'slot-2', {'notes': 'bring the dolly'});
      await settle([a, b]);
      final card = (await a.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single;
      expect(card.isFromRestore, isFalse);

      expect(
        await a.decide(card.id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      await settle([a, b]);

      await expectLive(
        [a, b],
        {
          ('shooting_days', 'day-1'): true,
          ('shooting_slots', 'slot-1'): true,
          ('shooting_slots', 'slot-2'): true,
        },
      );
    });

    test('leaving it deleted over a restore keeps the decision of the restore', () async {
      final (a, b) = await (() async {
        final (a, b, _) = await shared((a) => a.insertShot('shot-1'));

        return (a, b);
      })();
      await a.deleteRow('shots', 'shot-1');
      await b.setColumns('shots', 'shot-1', {'framing': 'from B'});
      await settle([a, b]);
      final card = (await a.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single;

      expect(
        await a.decide(card.id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      expect(
        await a.decide(card.id, OcptConflictChoice.leaveDeleted),
        OcptConflictResolveOutcome.resolved,
      );
      await settle([a, b]);

      for (final replica in [a, b]) {
        final decisions = await replica.database
            .select(replica.database.ocptSyncConflictDecisionsTable)
            .get();
        expect(decisions, hasLength(2), reason: replica.deviceId);
        expect(decisions.where((row) => row.isDeleted), isEmpty, reason: replica.deviceId);
        expect(await replica.read('shots', 'shot-1', 'is_deleted'), 1);
      }
    });

    test('several editors: restoring one card records what it replaces, and restoring the other '
        'on the now live row applies its values the same way', () async {
      final (a, b, _) = await shared((a) => a.insertShot('shot-1'));
      final c = await a.copyTo('device-c', File('${tempDir.path}/c.ocpt'));
      replicas.add(c);
      await c.sync(relay);
      await a.deleteRow('shots', 'shot-1');
      await b.setColumns('shots', 'shot-1', {'framing': 'from B'});
      await c.setColumns('shots', 'shot-1', {'framing': 'from C'});
      await settle([a, b, c]);

      final cards = await a.conflictsOf(OcptSyncConflictKind.editVersusDelete);
      expect(cards, hasLength(2));
      final current = (await a.read('shots', 'shot-1', 'framing'))! as String;
      OcptSyncConflictRow cardWith({required bool isCurrent}) => cards.firstWhere(
        (card) => (ocptDecodeFieldValues(card.loserText)['framing'] == current) == isCurrent,
      );
      final replacing = cardWith(isCurrent: false);
      final other = cardWith(isCurrent: true);
      final replacingValue = ocptDecodeFieldValues(replacing.loserText)['framing'];

      expect(
        await a.decide(replacing.id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      expect(await a.read('shots', 'shot-1', 'framing'), replacingValue);
      // The two edits met before (a conflict of their own): what a restore tells is its own.
      Future<List<OcptSyncConflictRow>> told() async => [
        for (final row in await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten))
          if (row.winnerDeviceId == 'device-a') row,
      ];
      var recorded = await told();
      expect(recorded, hasLength(1), reason: 'what the restore replaced is kept');
      expect(a.loserValue(recorded.single), current);
      expect(a.winnerValue(recorded.single), replacingValue);

      expect(
        await a.decide(other.id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );
      expect(await a.read('shots', 'shot-1', 'framing'), current);
      recorded = await told();
      expect(recorded, hasLength(2), reason: 'the second restore applied its values and told it');
      await settle([a, b, c]);

      await expectSameConflicts([a, b, c]);
      for (final replica in [a, b, c]) {
        expect(await replica.read('shots', 'shot-1', 'framing'), current);
        expect(await replica.read('shots', 'shot-1', 'is_deleted'), 0);
      }
    });

    test('an old card of a row restored otherwise, edited and deleted again does not overwrite '
        'newer text without telling it', () async {
      final (a, b, _) = await shared((a) => a.insertShot('shot-1'));
      await a.deleteRow('shots', 'shot-1');
      await b.setColumns('shots', 'shot-1', {'framing': 'old text of B'});
      await settle([a, b]);
      final card = (await a.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single;
      await a.setColumns('shots', 'shot-1', {'is_deleted': 0, 'framing': 'newer text of A'});
      await a.deleteRow('shots', 'shot-1');
      await settle([a, b]);

      expect(
        await a.decide(card.id, OcptConflictChoice.restore),
        OcptConflictResolveOutcome.resolved,
      );

      expect(await a.read('shots', 'shot-1', 'framing'), 'old text of B');
      final told = [
        for (final row in await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten))
          if (a.loserValue(row) == 'newer text of A') row,
      ];
      expect(told, hasLength(1));
    });
  });
}
