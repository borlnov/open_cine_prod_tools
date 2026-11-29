// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the randomised convergence test: three replicas over two relays make random edits, deletes,
/// decisions and syncs in random order, then settle.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const tables = [
    'shots',
    'shooting_days',
    'shooting_slots',
    'sync_conflicts',
    'sync_conflict_decisions',
    'people',
  ];

  Future<List<String>> dump(OcptSyncReplica replica) async {
    final lines = <String>[];
    for (final table in tables) {
      final rows = await replica.database.customSelect('SELECT * FROM $table ORDER BY id').get();
      for (final row in rows) {
        // `detected_at` and the decision time are written by whichever replica stamped the row last.
        lines.add('$table ${row.data}');
      }
    }

    return lines;
  }

  for (final seed in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]) {
    test('three replicas, two relays, random operations (seed $seed): same values, same conflicts, '
        'same decisions, and quiet once settled', () async {
      final random = Random(seed);
      final tempDir = await createRelayDirectory('ocpt_field_random_');
      final relays = [
        OcptFolderRemoteStorage(Directory('${tempDir.path}/r1')..createSync()),
        OcptFolderRemoteStorage(Directory('${tempDir.path}/r2')..createSync()),
      ];
      final a = await OcptSyncReplica.first('device-a');
      final all = [a];
      addTearDown(() async {
        for (final replica in all) {
          await replica.close();
        }
        await tempDir.delete(recursive: true);
      });

      await a.insertDay('day-1');
      for (final id in ['slot-1', 'slot-2']) {
        await a.insertSlot(id, 'day-1');
      }
      for (final id in ['shot-1', 'shot-2', 'shot-3']) {
        await a.insertShot(id);
      }
      for (final id in ['person-1', 'person-2']) {
        await a.insertPerson(id);
      }
      final tokens = <String, Set<String>>{'person-1': {}, 'person-2': {}};
      await a.sync(relays[0]);
      for (final id in ['device-b', 'device-c']) {
        final copy = await a.copyTo(id, File('${tempDir.path}/$id.ocpt'));
        all.add(copy);
        await copy.sync(relays[0]);
      }

      Future<void> sync(OcptSyncReplica replica) async {
        final which = random.nextInt(2);
        if (random.nextInt(3) == 0) {
          final pulled = await replica.changesetService.pullAndApply(
            database: replica.database,
            storage: relays[which],
            relayId: 'relay-${which + 1}',
          );
          expect(pulled.status.isSuccess, isTrue);
        } else {
          await replica.sync(relays[which], relayId: 'relay-${which + 1}');
        }
      }

      var counter = 0;
      for (var step = 0; step < 60; step++) {
        final replica = all[random.nextInt(all.length)];
        switch (random.nextInt(10)) {
          case 0 || 1 || 2:
            final shot = 'shot-${1 + random.nextInt(3)}';
            if (await replica.read('shots', shot, 'is_deleted') == 0) {
              final column = ['framing', 'notes', 'shot_size', 'sort_key'][random.nextInt(4)];
              await replica.setColumns('shots', shot, {column: 'v${counter++}'});
            }
          case 3:
            final slot = 'slot-${1 + random.nextInt(2)}';
            if (await replica.read('shooting_slots', slot, 'is_deleted') == 0) {
              await replica.setColumns('shooting_slots', slot, {'notes': 'n${counter++}'});
            }
          case 4:
            if (random.nextInt(3) == 0) {
              final shot = 'shot-${1 + random.nextInt(3)}';
              if (await replica.read('shots', shot, 'is_deleted') == 0) {
                await replica.deleteRow('shots', shot);
              }
            } else if (random.nextInt(4) == 0 &&
                await replica.read('shooting_days', 'day-1', 'is_deleted') == 0) {
              await replica.deleteRowsTogether([
                ('shooting_days', 'day-1'),
                ('shooting_slots', 'slot-1'),
                ('shooting_slots', 'slot-2'),
              ]);
            }
          case 5 || 6:
            final open = (await replica.fieldConflicts()).conflicts.where((c) => c.isOpen).toList();
            if (open.isNotEmpty) {
              final conflict = open[random.nextInt(open.length)];
              final choices = conflict.isEditVersusDelete
                  ? [OcptConflictChoice.restore, OcptConflictChoice.leaveDeleted]
                  : [
                      OcptConflictChoice.keep,
                      OcptConflictChoice.takeOther,
                      OcptConflictChoice.edit,
                    ];
              await replica.decide(
                conflict.id,
                choices[random.nextInt(choices.length)],
                editedValue: 'e${counter++}',
              );
            }
          case 7:
            final person = 'person-${1 + random.nextInt(2)}';
            if (await replica.read('people', person, 'is_deleted') == 0) {
              if (random.nextInt(6) == 0) {
                await replica.erasePerson(person);
              } else {
                final token = 'secret-${counter++}';
                tokens[person]!.add(token);
                await replica.setColumns('people', person, {
                  random.nextBool() ? 'notes' : 'first_name': token,
                });
              }
            }
          default:
            await sync(replica);
        }
      }

      Future<int> total() async =>
          await relayChangesetCount(relays[0]) + await relayChangesetCount(relays[1]);

      for (var round = 0; round < 6; round++) {
        for (final replica in all) {
          await replica.sync(relays[0]);
          await replica.sync(relays[1], relayId: 'relay-2');
        }
      }
      final count = await total();
      for (final replica in all) {
        await replica.sync(relays[0]);
        await replica.sync(relays[1], relayId: 'relay-2');
      }

      final first = await dump(all.first);
      for (final replica in all.skip(1)) {
        expect(await dump(replica), first, reason: replica.deviceId);
      }
      final verdicts = {
        for (final replica in all)
          replica.deviceId: ([
            for (final c in (await replica.fieldConflicts()).conflicts)
              '${c.id}:${c.verdict.phase}',
          ]..sort()).join(),
      };
      expect(verdicts.values.toSet(), hasLength(1), reason: '$verdicts');
      expect(await total(), count, reason: 'no further changeset once settled');
      for (final person in tokens.keys) {
        if (await all.first.read('people', person, 'is_deleted') == 1) {
          for (final replica in all) {
            final raw = await replica.rawContent();
            for (final token in tokens[person]!) {
              expect(raw.contains(token), isFalse, reason: '${replica.deviceId} holds $token');
            }
          }
        }
      }
    });
  }
}
