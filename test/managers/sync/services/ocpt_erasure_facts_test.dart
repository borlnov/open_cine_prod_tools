// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erasure_scrub.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the erasure of a person as a fact, and of what it does and does not reach.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_erasure_facts_');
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

  Future<OcptSyncReplica> first() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertProjectInfo();

    return a;
  }

  group('a version restore is no erasure', () {
    for (final undoneBeforeSync in [false, true]) {
      test('tombstoning a person by restoring an older version, then undoing it, leaves them '
          'intact everywhere (${undoneBeforeSync ? 'undone before' : 'undone after'} the '
          'restore reaches the other replica)', () async {
        final a = await first();
        final before = await a.createVersion('without the person');
        await a.insertPerson('person-1');
        await a.setColumns('people', 'person-1', {'first_name': 'Jean', 'notes': 'keep me'});
        await a.sync(relay);
        final b = await join(a, 'device-b');
        // B is offline for the rest, and its clock runs far ahead.
        for (var i = 0; i < 40; i++) {
          await b.setColumns('people', 'person-1', {'email': 'jean$i@example.org'});
        }

        expect(await a.restoreVersion(before), OcptProjectRestoreStatus.ok);
        expect(await a.read('people', 'person-1', 'is_deleted'), 1);
        if (!undoneBeforeSync) {
          await a.sync(relay);
        }
        final safety = (await a.versionIds()).last;
        expect(await a.restoreVersion(safety), OcptProjectRestoreStatus.ok);
        await settle([a, b]);

        for (final replica in [a, b]) {
          expect(
            await replica.read('people', 'person-1', 'is_deleted'),
            0,
            reason: replica.deviceId,
          );
          expect(await replica.read('people', 'person-1', 'first_name'), 'Jean');
          expect(await replica.read('people', 'person-1', 'notes'), 'keep me');
        }
      });
    }

    test('an erasure on one replica, then the restore of an older version on another, leaves the '
        'person erased on both', () async {
      final a = await first();
      await a.insertPerson('person-1');
      await a.setColumns('people', 'person-1', {'first_name': 'Jean', 'notes': 'secret notes'});
      await a.sync(relay);
      final b = await join(a, 'device-b');
      final withPerson = await b.createVersion('with the person');

      await a.erasePerson('person-1');
      await settle([a, b]);
      expect(await b.read('people', 'person-1', 'first_name'), '');
      expect(
        await b.database.select(b.database.ocptLocalErasuresTable).get(),
        hasLength(1),
        reason: 'the fact is recorded where the restore will read it',
      );

      expect(await b.restoreVersion(withPerson), OcptProjectRestoreStatus.ok);
      await settle([a, b]);

      for (final replica in [a, b]) {
        expect(await replica.read('people', 'person-1', 'first_name'), '');
        expect(await replica.read('people', 'person-1', 'notes'), '');
        expect(await replica.read('people', 'person-1', 'is_deleted'), 1);
      }
    });

    test('a person restored away on a replica that has not heard of the erasure is erased again '
        'when it does', () async {
      final a = await first();
      await a.insertPerson('person-1');
      await a.sync(relay);
      final b = await join(a, 'device-b');
      final withPerson = await b.createVersion('with the person');
      await b.setColumns('people', 'person-1', {'notes': 'secret notes of B'});
      await a.erasePerson('person-1');
      await a.sync(relay);

      expect(await b.restoreVersion(withPerson), OcptProjectRestoreStatus.ok);
      await settle([a, b]);

      for (final replica in [a, b]) {
        expect(await replica.read('people', 'person-1', 'notes'), '');
        expect(await replica.read('people', 'person-1', 'is_deleted'), 1);
      }
    });
  });

  group('an old local erasure', () {
    test('is no fact for a person a restore brought back, and drives nothing any more', () async {
      final a = await first();
      await a.insertPerson('person-1');
      await a.insertPerson('person-2');
      await a.setColumns('people', 'person-1', {'first_name': 'Jean', 'notes': 'keep me'});
      await a.setColumns('people', 'person-2', {'is_deleted': 1});
      for (final id in ['person-1', 'person-2']) {
        await a.database
            .into(a.database.ocptLocalErasuresTable)
            .insert(
              OcptLocalErasuresTableCompanion.insert(personId: id, erasedAt: DateTime.utc(2026)),
            );
      }

      await a.changesetService.syncErasureFacts(database: a.database, deviceId: 'device-a');

      final facts = await a.database.select(a.database.ocptPersonErasuresTable).get();
      expect(facts.map((row) => row.personId), ['person-2']);
      expect(await a.read('people', 'person-1', 'first_name'), 'Jean');
      expect(await a.read('people', 'person-1', 'notes'), 'keep me');
      expect(await a.read('people', 'person-1', 'is_deleted'), 0);
      final local = await a.database.select(a.database.ocptLocalErasuresTable).get();
      expect(local.map((row) => row.personId), ['person-2']);
    });
  });

  group('once somebody was erased', () {
    test('a changeset re-strips the parked payloads and rescans the conflicts only for a new fact '
        'or for the rows it brings', () async {
      final a = await first();
      await a.insertPerson('person-1');
      await a.insertPerson('person-3');
      await a.insertPerson('person-4');
      await a.sync(relay);
      final z = await join(a, 'device-z');
      await a.erasePerson('person-1');
      Uint8List payload(String person) => Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 2,
            'fieldStamps': [
              {
                'tableName': 'people',
                'rowId': person,
                'columnName': 'notes',
                'value': 'secret of $person',
                'version': 900,
                'deviceId': 'device-y',
              },
            ],
          }),
        ),
      );
      for (final (sequence, person) in [(1, 'person-1'), (2, 'person-3')]) {
        await a.database
            .into(a.database.ocptSyncParkedChangesetsTable)
            .insert(
              OcptSyncParkedChangesetsTableCompanion.insert(
                relayId: 'relay-other',
                sequence: sequence,
                changesetId: 'c$sequence',
                originDeviceId: 'device-y',
                payload: payload(person),
                reason: OcptParkedChangesetReason.newerPeer,
                parkedAt: DateTime.utc(2026),
              ),
            );
      }
      await a.database
          .into(a.database.ocptSyncConflictsTable)
          .insert(
            OcptSyncConflictsTableCompanion.insert(
              id: 'planted',
              kind: OcptSyncConflictKind.fieldOverwritten,
              targetTableName: 'people',
              rowId: 'person-1',
              loserText: const Value('"planted secret"'),
              detectedAt: DateTime.utc(2026),
            ),
          );
      Future<String> parkedText(int sequence) async => utf8.decode(
        (await a.database.select(a.database.ocptSyncParkedChangesetsTable).get())
            .firstWhere((row) => row.sequence == sequence)
            .payload,
      );

      await z.setColumns('people', 'person-4', {'notes': 'unrelated'});
      await settle([a, z]);

      expect(await a.read('people', 'person-4', 'notes'), 'unrelated');
      expect(await parkedText(1), contains('secret of person-1'), reason: 'no new fact');
      expect(await parkedText(2), contains('secret of person-3'), reason: 'no new fact');
      expect((await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten)).map((c) => c.id), [
        'planted',
      ], reason: 'a conflict the changeset did not bring is not rescanned');

      await z.erasePerson('person-3');
      await settle([a, z]);

      expect(await parkedText(2), isNot(contains('secret of person-3')));
      expect(await parkedText(1), contains('secret of person-1'));
    });
  });

  group('what an erasure reaches', () {
    test('a conflict about a location whose contact was erased is kept', () async {
      final a = await first();
      await a.insertPerson('person-1');
      await a.insertLocation('loc-1');
      await a.setColumns('locations', 'loc-1', {'contact_person_id': 'person-1'});
      await a.sync(relay);
      final b = await join(a, 'device-b');
      await a.setColumns('locations', 'loc-1', {'notes': 'from A'});
      await b.setColumns('locations', 'loc-1', {'notes': 'from B'});
      await settle([a, b]);

      await a.erasePerson('person-1');
      await settle([a, b]);

      for (final replica in [a, b]) {
        final conflicts = await replica.conflictsOf(OcptSyncConflictKind.fieldOverwritten);
        expect(conflicts, hasLength(1), reason: replica.deviceId);
        expect(conflicts.single.loserText, isNotEmpty);
      }
    });

    test(
      'a value that holds the id of the erased person is erased, and the rows only they own',
      () async {
        final a = await first();
        await a.insertPerson('person-1');
        await a.insertPerson('person-2');
        await a.insertLocation('loc-1');
        await a.sync(relay);
        final b = await join(a, 'device-b');
        await a.setColumns('locations', 'loc-1', {'contact_person_id': 'person-1'});
        await b.setColumns('locations', 'loc-1', {'contact_person_id': 'person-2'});
        await settle([a, b]);
        expect(await a.conflictsOf(OcptSyncConflictKind.fieldJournal), hasLength(1));

        await a.erasePerson('person-1');
        await a.erasePerson('person-2');

        expect(
          await a.conflictsOf(OcptSyncConflictKind.fieldJournal),
          isEmpty,
          reason: 'the erasure scrubs by itself, with no changeset to wait for',
        );
        await settle([a, b]);
        expect(await b.conflictsOf(OcptSyncConflictKind.fieldJournal), isEmpty);
      },
    );

    test('the conflicts about the person are scrubbed in the erasure itself', () async {
      final a = await first();
      await a.insertPerson('person-1');
      await a.sync(relay);
      final b = await join(a, 'device-b');
      await a.setColumns('people', 'person-1', {'notes': 'note of A'});
      await b.setColumns('people', 'person-1', {'notes': 'note of B'});
      await settle([a, b]);
      expect(await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten), hasLength(1));

      await a.erasePerson('person-1');

      expect(await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
      final raw = await a.rawContent();
      expect(raw, isNot(contains('note of A')));
      expect(raw, isNot(contains('note of B')));
    });

    test('a parked changeset loses what concerns the erased person, when they are erased and when '
        'it is parked', () async {
      final a = await first();
      await a.insertPerson('person-1');
      await a.insertPerson('person-2');
      await a.sync(relay);
      Uint8List payload(String person) => Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': 2,
            'fieldStamps': [
              for (final column in ['firstName', 'notes'])
                {
                  'tableName': 'people',
                  'rowId': person,
                  'columnName': column,
                  'value': 'secret of $person',
                  'version': 900,
                  'deviceId': 'device-z',
                },
              {
                'tableName': 'shots',
                'rowId': 'shot-9',
                'columnName': 'framing',
                'value': 'kept',
                'version': 900,
                'deviceId': 'device-z',
              },
            ],
          }),
        ),
      );
      await a.database
          .into(a.database.ocptSyncParkedChangesetsTable)
          .insert(
            OcptSyncParkedChangesetsTableCompanion.insert(
              relayId: 'relay-1',
              sequence: 1,
              changesetId: 'c1',
              originDeviceId: 'device-z',
              payload: payload('person-1'),
              reason: OcptParkedChangesetReason.newerPeer,
              parkedAt: DateTime.utc(2026),
            ),
          );
      await a.database
          .into(a.database.ocptSyncParkedChangesetsTable)
          .insert(
            OcptSyncParkedChangesetsTableCompanion.insert(
              relayId: 'relay-1',
              sequence: 2,
              changesetId: 'c2',
              originDeviceId: 'device-z',
              payload: Uint8List.fromList(utf8.encode('not json at all person-1')),
              reason: OcptParkedChangesetReason.unreadable,
              parkedAt: DateTime.utc(2026),
            ),
          );

      await a.erasePerson('person-1');

      final parked = await a.database.select(a.database.ocptSyncParkedChangesetsTable).get();
      final firstPayload = utf8.decode(parked.firstWhere((row) => row.sequence == 1).payload);
      expect(firstPayload, isNot(contains('secret of person-1')));
      expect(firstPayload, contains('kept'));
      // What cannot be read as JSON is left as it is.
      expect(
        utf8.decode(parked.firstWhere((row) => row.sequence == 2).payload),
        contains('person-1'),
      );

      final stripped = await OcptErasureScrub.stripPayload(
        database: a.database,
        payload: payload('person-1'),
      );
      expect(utf8.decode(stripped!), isNot(contains('secret of person-1')));
      expect(
        await OcptErasureScrub.stripPayload(database: a.database, payload: payload('person-2')),
        isNull,
        reason: 'person-2 is not erased',
      );
    });
  });
}
