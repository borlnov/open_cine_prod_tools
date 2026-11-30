// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// How many seeds the randomised test runs: the repository keeps a few, a hunt for a rare
/// divergence passes a larger number as the environment variable `OCPT_SEEDS=200`.
final _seedCount = int.tryParse(Platform.environment['OCPT_SEEDS'] ?? '') ?? 12;

/// Run the randomised convergence test: replicas over two relays make random edits, deletes,
/// version restores and their undo, erasures, decisions and syncs in random order, one of them
/// joining late from a copy of another, then settle.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const tables = [
    'shots',
    'shooting_days',
    'shooting_slots',
    'locations',
    'sync_conflicts',
    'sync_conflict_decisions',
    'people',
    'person_erasures',
    'roles',
    'role_candidates',
    'person_skills',
  ];

  Future<List<String>> dump(OcptSyncReplica replica) async {
    final lines = <String>[];
    for (final table in tables) {
      final rows = await replica.database
          .customSelect(
            'SELECT * FROM $table ORDER BY ${table == 'person_erasures' ? 'person_id' : 'id'}',
          )
          .get();
      for (final row in rows) {
        // Every column is compared: the row a replica stamped last is the one all of them hold.
        lines.add('$table ${row.data}');
      }
    }

    return lines;
  }

  for (final seed in List.generate(_seedCount, (i) => i + 1)) {
    test('replicas, two relays, random operations (seed $seed): same values, same conflicts, '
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

      final nowhere = OcptFolderRemoteStorage(Directory('${tempDir.path}/nowhere')..createSync());
      await a.insertProjectInfo();
      await a.insertDay('day-1');
      for (final id in ['loc-1', 'loc-2', 'loc-3']) {
        await a.insertLocation(id);
      }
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
      var hasJoinedLate = false;
      for (var step = 0; step < 70; step++) {
        final replica = all[random.nextInt(all.length)];
        switch (random.nextInt(16)) {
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
            final fields = await replica.fieldConflicts();
            final open = [
              ...fields.conflicts.where((c) => c.isOpen),
              if (random.nextInt(3) == 0) ...fields.journal,
            ];
            if (open.isNotEmpty) {
              final conflict = open[random.nextInt(open.length)];
              final choices = conflict.isEditVersusDelete
                  ? [OcptConflictChoice.restore, OcptConflictChoice.leaveDeleted]
                  : conflict.isJournal
                  ? [OcptConflictChoice.takeOther]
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
          case 8:
            // A reference: a slot's location, a location's contact.
            if (random.nextBool()) {
              final slot = 'slot-${1 + random.nextInt(2)}';
              final location = 'loc-${1 + random.nextInt(3)}';
              if (await replica.read('shooting_slots', slot, 'is_deleted') == 0 &&
                  await replica.read('locations', location, 'is_deleted') == 0) {
                await replica.setColumns('shooting_slots', slot, {'location_id': location});
              }
            } else {
              final location = 'loc-${1 + random.nextInt(3)}';
              final person = 'person-${1 + random.nextInt(2)}';
              if (await replica.read('locations', location, 'is_deleted') == 0 &&
                  await replica.read('people', person, 'is_deleted') == 0) {
                await replica.setColumns('locations', location, {'contact_person_id': person});
              }
            }
          case 9:
            final location = 'loc-${1 + random.nextInt(3)}';
            if (random.nextInt(3) == 0 &&
                await replica.read('locations', location, 'is_deleted') == 0) {
              await replica.deleteRow('locations', location);
            } else if (await replica.read('locations', location, 'is_deleted') == 0) {
              await replica.setColumns('locations', location, {'notes': 'l${counter++}'});
            }
          case 10:
            await replica.createVersion('v${counter++}');
          case 11:
            // A restore of a version, or the undo of the last one.
            final ids = await replica.versionIds();
            if (ids.isNotEmpty) {
              await replica.restoreVersion(
                random.nextBool() ? ids.last : ids[random.nextInt(ids.length)],
              );
            }
          case 12:
            if (!hasJoinedLate && step > 25) {
              hasJoinedLate = true;
              final from = all[random.nextInt(all.length)];
              final copy = await from.copyTo('device-d', File('${tempDir.path}/device-d.ocpt'));
              all.add(copy);
              await copy.sync(relays[1], relayId: 'relay-2');
            }
          case 13:
            // A save whose edit started from an older value than the one stored: the value it
            // replaces is told, whichever device wrote it, and every replica agrees on it.
            final shot = 'shot-${1 + random.nextInt(3)}';
            if (await replica.read('shots', shot, 'is_deleted') == 0) {
              await replica.saveWithStaleBase(
                shot,
                random.nextBool() ? 'framing' : 'shotSize',
                'v${counter++}',
                staleBase: random.nextBool() ? 'never-stored' : 'v${random.nextInt(counter + 1)}',
              );
            }
          case 14:
            // Bringing back, or not, a row a version restore tombstoned.
            final cards = [
              for (final row in await replica.conflicts())
                if (!row.isDeleted &&
                    row.kind == OcptSyncConflictKind.editVersusDelete &&
                    row.isFromRestore)
                  row,
            ];
            if (cards.isNotEmpty) {
              await replica.decide(
                cards[random.nextInt(cards.length)].id,
                random.nextBool() ? OcptConflictChoice.restore : OcptConflictChoice.leaveDeleted,
              );
            }
          case 15:
            // A changeset that waits for a row carried by the other relay only: it is parked by
            // whoever reads it first, around any erasure that happens meanwhile.
            final person = 'person-${1 + random.nextInt(2)}';
            if (await replica.read('people', person, 'is_deleted') == 0) {
              final role = 'role-${counter++}';
              await replica.insertRow(
                replica.database.ocptRolesTable,
                role,
                OcptRolesTableCompanion.insert(id: role, name: role, kind: OcptRoleKind.speaking),
              );
              await replica.sync(nowhere);
              await replica.sync(relays[1], relayId: 'relay-2');
              final token = 'secret-${counter++}';
              tokens[person]!.add(token);
              await replica.insertRow(
                replica.database.ocptPersonSkillsTable,
                'skill-$counter',
                OcptPersonSkillsTableCompanion.insert(
                  id: 'skill-$counter',
                  personId: person,
                  label: Value(token),
                ),
              );
              await replica.insertRow(
                replica.database.ocptRoleCandidatesTable,
                'cand-$counter',
                OcptRoleCandidatesTableCompanion.insert(
                  id: 'cand-$counter',
                  roleId: role,
                  personId: person,
                ),
              );
              counter++;
            }
          default:
            await sync(replica);
        }
      }

      Future<int> total() async =>
          await relayChangesetCount(relays[0]) + await relayChangesetCount(relays[1]);

      for (var round = 0; round < 8; round++) {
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
      for (final replica in all) {
        expect(
          await replica.database.select(replica.database.ocptSyncParkedChangesetsTable).get(),
          isEmpty,
          reason: '${replica.deviceId} holds nothing parked once settled',
        );
      }
      for (final person in tokens.keys) {
        if (await all.first.read('people', person, 'is_deleted') == 1 &&
            (await all.first.database.select(all.first.database.ocptPersonErasuresTable).get()).any(
              (fact) => fact.personId == person,
            )) {
          for (final replica in all) {
            final raw = await replica.rawContent();
            for (final token in tokens[person]!) {
              // A version cut before the erasure keeps the text it was cut with, and is scrubbed
              // where it is read.
              final versions = await replica.database
                  .select(replica.database.ocptProjectVersionsTable)
                  .get();
              final pattern = RegExp('$token(?!\\d)');
              final holders = versions.fold(
                0,
                (sum, v) => sum + pattern.allMatches(v.payload).length,
              );
              expect(
                pattern.allMatches(raw).length,
                holders,
                reason: '${replica.deviceId} holds $token outside its versions',
              );
            }
          }
        }
      }
    });
  }
}
