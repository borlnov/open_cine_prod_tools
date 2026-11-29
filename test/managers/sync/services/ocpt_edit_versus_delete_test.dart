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
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of an edit meeting a delete, and of what erasing a person leaves of a conflict.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_edit_versus_delete_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<(OcptSyncReplica, OcptSyncReplica)> shared(
    Future<void> Function(OcptSyncReplica) seed,
  ) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await seed(a);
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

  for (final deleterIsA in [true, false]) {
    test('a row edited on one side and deleted on the other is one conflict about the row '
        '(${deleterIsA ? 'A' : 'B'} deletes)', () async {
      final (a, b) = await shared((a) => a.insertShot('shot-1'));
      final deleter = deleterIsA ? a : b;
      final editor = deleterIsA ? b : a;
      await deleter.deleteRow('shots', 'shot-1');
      await editor.setColumns('shots', 'shot-1', {'framing': 'wide', 'shot_size': 'WS'});
      await settle([a, b]);

      for (final replica in [a, b]) {
        expect(await replica.read('shots', 'shot-1', 'is_deleted'), 1);
        expect(await replica.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
        final conflicts = await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete);
        expect(conflicts, hasLength(1), reason: replica.deviceId);
        final conflict = conflicts.single;
        expect(conflict.rowId, 'shot-1');
        expect(conflict.winnerDeviceId, deleter.deviceId);
        expect(conflict.loserDeviceId, editor.deviceId);
        expect(ocptDecodeFieldValues(conflict.loserText), {'framing': 'wide', 'shotSize': 'WS'});
      }
      await expectSameConflicts([a, b]);
    });
  }

  test('a delete nobody edited against, and an edit of a live row, raise nothing', () async {
    final (a, b) = await shared((a) async {
      await a.insertShot('shot-1');
      await a.insertShot('shot-2');
    });
    await a.deleteRow('shots', 'shot-1');
    await b.setColumns('shots', 'shot-2', {'framing': 'wide'});
    await settle([a, b]);

    expect(await a.conflicts(), isEmpty);
    expect(await b.conflicts(), isEmpty);
  });

  test('an edit of an ignored column against a delete raises nothing', () async {
    final (a, b) = await shared((a) => a.insertShot('shot-1'));
    await a.deleteRow('shots', 'shot-1');
    await b.setColumns('shots', 'shot-1', {'sort_key': 'zz'});
    await settle([a, b]);

    expect(await a.conflicts(), isEmpty);
    expect(await b.conflicts(), isEmpty);
  });

  test('deleting a parent that tombstones its children in one tick is one conflict, on the row '
      'that was edited', () async {
    final (a, b) = await shared((a) async {
      await a.insertDay('day-1');
      await a.insertSlot('slot-1', 'day-1');
      await a.insertSlot('slot-2', 'day-1');
      await a.insertSlot('slot-3', 'day-1');
    });
    await a.deleteRowsTogether([
      ('shooting_days', 'day-1'),
      ('shooting_slots', 'slot-1'),
      ('shooting_slots', 'slot-2'),
      ('shooting_slots', 'slot-3'),
    ]);
    await b.setColumns('shooting_slots', 'slot-2', {'notes': 'bring the dolly'});
    await settle([a, b]);

    for (final replica in [a, b]) {
      final conflicts = await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete);
      expect(conflicts, hasLength(1), reason: replica.deviceId);
      expect(conflicts.single.targetTableName, 'shooting_slots');
      expect(conflicts.single.rowId, 'slot-2');
    }
    await expectSameConflicts([a, b]);
  });

  test('two long texts of an edited then deleted row give the one card of the row', () async {
    final (a, b) = await shared((a) => a.insertShot('shot-1'));
    await a.setColumns('shots', 'shot-1', {'framing': 'from A'});
    await a.deleteRow('shots', 'shot-1');
    await b.setColumns('shots', 'shot-1', {'framing': 'from B'});
    await settle([a, b]);

    for (final replica in [a, b]) {
      expect(await replica.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
      expect(await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete), hasLength(1));
    }
  });

  group('erasing a person', () {
    const secretA = 'allergic to the secret of A';
    const secretB = 'allergic to the secret of B';

    Future<void> expectNoTrace(OcptSyncReplica replica, List<String> secrets) async {
      final text = await replica.rawContent();
      for (final secret in secrets) {
        expect(text.contains(secret), isFalse, reason: '${replica.deviceId} holds "$secret"');
      }
    }

    for (final erasesBeforeDetection in [true, false]) {
      test('keeps no value of a conflict about them (erased '
          '${erasesBeforeDetection ? 'before' : 'after'} the conflict is detected)', () async {
        final (a, b) = await shared((a) => a.insertPerson('person-1'));
        await a.setColumns('people', 'person-1', {'notes': secretA});
        await b.setColumns('people', 'person-1', {'notes': secretB});
        if (erasesBeforeDetection) {
          await a.erasePerson('person-1');
        }
        await settle([a, b]);
        if (!erasesBeforeDetection) {
          expect(await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten), hasLength(1));
          await a.erasePerson('person-1');
          await settle([a, b]);
        }

        for (final replica in [a, b]) {
          expect(await replica.read('people', 'person-1', 'notes'), '');
          expect(await replica.read('people', 'person-1', 'is_deleted'), 1);
          for (final conflict in await replica.conflicts()) {
            expect(conflict.isDeleted, isTrue);
            expect('${conflict.winnerText}${conflict.loserText}', isEmpty);
          }
        }
        await expectSameConflicts([a, b]);
        await a.sync(relay);
        await b.sync(relay);
        await expectNoTrace(a, [secretA, secretB]);
        await expectNoTrace(b, [secretA, secretB]);
      });
    }

    test('removes only their id from the card of another row, and keeps the card and its '
        'decisions', () async {
      final (a, b) = await shared((a) async {
        await a.insertPerson('person-1');
        await a.insertLocation('loc-1');
      });
      await a.deleteRow('locations', 'loc-1');
      await b.setColumns('locations', 'loc-1', {
        'notes': 'bring the keys',
        'contact_person_id': 'person-1',
      });
      await settle([a, b]);
      final card = (await a.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single;
      expect(ocptDecodeFieldValues(card.loserText), containsPair('contactPersonId', 'person-1'));
      expect(await a.decide(card.id, OcptConflictChoice.leaveDeleted), isNotNull);
      await settle([a, b]);

      await a.erasePerson('person-1');
      await settle([a, b]);

      for (final replica in [a, b]) {
        final cards = await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete);
        expect(cards, hasLength(1), reason: replica.deviceId);
        expect(ocptDecodeFieldValues(cards.single.loserText), {'notes': 'bring the keys'});
        final decisions = await replica.database
            .select(replica.database.ocptSyncConflictDecisionsTable)
            .get();
        expect(decisions.where((row) => !row.isDeleted), hasLength(1), reason: replica.deviceId);
        expect(await replica.rawContent(), isNot(contains('"person-1"')));
      }
      await expectSameConflicts([a, b]);
    });

    test('is no edit-versus-delete conflict: nothing can restore them', () async {
      final (a, b) = await shared((a) async {
        await a.insertPerson('person-1');
      });
      await a.erasePerson('person-1');
      await b.setColumns('people', 'person-1', {'notes': secretB, 'first_name': 'Jean'});
      await settle([a, b]);

      for (final replica in [a, b]) {
        expect(
          await replica.conflicts(),
          everyElement(isA<OcptSyncConflictRow>().having((c) => c.isDeleted, 'isDeleted', true)),
        );
        expect(await replica.read('people', 'person-1', 'notes'), '');
        expect(await replica.read('people', 'person-1', 'first_name'), '');
      }
      await a.sync(relay);
      await b.sync(relay);
      await expectNoTrace(a, [secretB, 'Jean']);
      await expectNoTrace(b, [secretB, 'Jean']);
    });
  });
}
