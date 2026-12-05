// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erasure_scrub.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the changesets parked around an erasure: what is taken out of a parked payload
/// must leave a payload that still applies, and the changesets behind it with it.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  late OcptFolderRemoteStorage extra;
  late OcptFolderRemoteStorage nowhere;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_erased_parked_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
    extra = OcptFolderRemoteStorage(Directory('${tempDir.path}/extra')..createSync());
    nowhere = OcptFolderRemoteStorage(Directory('${tempDir.path}/nowhere')..createSync());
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

  /// Build A and Z over one project, holding a person, a location and a role that only `extra`
  /// will carry to A once Z has written it.
  Future<(OcptSyncReplica, OcptSyncReplica)> pair() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertProjectInfo();
    await a.insertPerson('person-1');
    await a.insertLocation('loc-1');
    await a.sync(relay);
    final z = await a.copyTo('device-z', File('${tempDir.path}/z.ocpt'));
    replicas.add(z);
    await z.sync(relay);

    return (a, z);
  }

  /// Make Z write the role A will lack (carried by `extra` only), then leave that behind it.
  Future<void> writeRoleApart(OcptSyncReplica z) async {
    await z.insertRow(
      z.database.ocptRolesTable,
      'role-new',
      OcptRolesTableCompanion.insert(id: 'role-new', name: 'New role', kind: OcptRoleKind.speaking),
    );
    await z.sync(nowhere);
    await z.sync(extra, relayId: 'relay-extra');
  }

  Future<void> writeOwnedRows(OcptSyncReplica z, String personId) async {
    await z.insertRow(
      z.database.ocptPersonSkillsTable,
      'skill-$personId',
      OcptPersonSkillsTableCompanion.insert(
        id: 'skill-$personId',
        personId: personId,
        label: const Value('SECRET-SKILL'),
      ),
    );
    await z.insertRow(
      z.database.ocptPersonPositionsTable,
      'position-$personId',
      OcptPersonPositionsTableCompanion.insert(id: 'position-$personId', personId: personId),
    );
    await z.insertRow(
      z.database.ocptRoleCandidatesTable,
      'cand-$personId',
      OcptRoleCandidatesTableCompanion.insert(
        id: 'cand-$personId',
        roleId: 'role-new',
        personId: personId,
        notes: const Value('SECRET-CANDIDACY'),
      ),
    );
    await z.insertRow(
      z.database.ocptAssetsTable,
      'asset-$personId',
      OcptAssetsTableCompanion.insert(
        id: 'asset-$personId',
        kind: OcptAssetKind.document,
        path: '/SECRET-PATH/file.pdf',
        addedAt: DateTime.utc(2026),
        personId: Value(personId),
      ),
    );
  }

  Future<void> expectBlankOwnedRows(OcptSyncReplica replica, String personId) async {
    final reason = replica.deviceId;
    expect(await replica.read('person_skills', 'skill-$personId', 'label'), '', reason: reason);
    expect(await replica.read('person_skills', 'skill-$personId', 'is_deleted'), 1);
    expect(await replica.read('person_positions', 'position-$personId', 'is_deleted'), 1);
    expect(await replica.read('role_candidates', 'cand-$personId', 'notes'), '', reason: reason);
    expect(await replica.read('role_candidates', 'cand-$personId', 'is_deleted'), 1);
    expect(await replica.read('assets', 'asset-$personId', 'path'), '', reason: reason);
    expect(await replica.read('assets', 'asset-$personId', 'is_deleted'), 1);
  }

  Future<void> expectConverged(OcptSyncReplica a, OcptSyncReplica z) async {
    await settle([a, z]);
    final count = await relayChangesetCount(relay);
    await settle([a, z]);
    expect(await relayChangesetCount(relay), count, reason: 'the replicas quiesce');
    expect(await a.conflictSummary(), await z.conflictSummary());
    for (final replica in [a, z]) {
      final raw = await replica.rawContent();
      expect(raw, isNot(contains('SECRET-')), reason: replica.deviceId);
    }
  }

  for (final erasedFirst in [false, true]) {
    final order = erasedFirst ? 'erased before it is parked' : 'parked before the erasure';

    test('rows only an erased person owns, $order, apply when their dependency comes and '
        'free the changesets behind them', () async {
      final (a, z) = await pair();
      await writeRoleApart(z);
      await writeOwnedRows(z, 'person-1');
      await z.sync(relay);
      await z.setColumns('locations', 'loc-1', {'notes': 'later note of Z'});
      await z.sync(relay);

      if (erasedFirst) {
        await a.erasePerson('person-1');
      }
      await a.sync(relay);
      expect(await a.database.select(a.database.ocptSyncParkedChangesetsTable).get(), isNotEmpty);
      if (!erasedFirst) {
        await a.erasePerson('person-1');
      }
      expect(await a.read('locations', 'loc-1', 'notes'), isNot('later note of Z'));

      await a.sync(extra, relayId: 'relay-extra');

      expect(await a.database.select(a.database.ocptSyncParkedChangesetsTable).get(), isEmpty);
      expect(await a.read('locations', 'loc-1', 'notes'), 'later note of Z');
      await expectBlankOwnedRows(a, 'person-1');
      await expectConverged(a, z);
      await expectBlankOwnedRows(z, 'person-1');
      expect(await z.read('locations', 'loc-1', 'notes'), 'later note of Z');
    });
  }

  test('a person nobody here knows yet, erased, comes blank with its rows and the role cast '
      'with it', () async {
    final (a, z) = await pair();
    await writeRoleApart(z);
    await z.insertRow(
      z.database.ocptPeopleTable,
      'person-2',
      OcptPeopleTableCompanion.insert(
        id: 'person-2',
        firstName: const Value('SECRET-FIRST'),
        notes: const Value('SECRET-NOTES'),
        email: const Value('SECRET@example.org'),
      ),
    );
    await z.insertRow(
      z.database.ocptRolesTable,
      'role-cast',
      OcptRolesTableCompanion.insert(
        id: 'role-cast',
        name: 'Cast',
        kind: OcptRoleKind.speaking,
        personId: const Value('person-2'),
      ),
    );
    await writeOwnedRows(z, 'person-2');
    await z.sync(relay);
    await z.setColumns('locations', 'loc-1', {'notes': 'later note of Z'});
    await z.sync(relay);
    await a.sync(relay);
    expect(await a.database.select(a.database.ocptSyncParkedChangesetsTable).get(), isNotEmpty);

    await a.database
        .into(a.database.ocptPersonErasuresTable)
        .insert(
          OcptPersonErasuresTableCompanion.insert(
            personId: 'person-2',
            erasedAt: DateTime.utc(2026),
          ),
        );
    await OcptErasureScrub.scrub(database: a.database, ownDeviceId: 'device-a');
    await a.sync(extra, relayId: 'relay-extra');

    expect(await a.database.select(a.database.ocptSyncParkedChangesetsTable).get(), isEmpty);
    expect(await a.read('locations', 'loc-1', 'notes'), 'later note of Z');
    expect(await a.read('people', 'person-2', 'first_name'), '');
    expect(await a.read('people', 'person-2', 'notes'), '');
    expect(await a.read('people', 'person-2', 'email'), '');
    expect(await a.read('people', 'person-2', 'is_deleted'), 1);
    expect(await a.read('roles', 'role-cast', 'person_id'), isNull);
    await expectBlankOwnedRows(a, 'person-2');
    final raw = await a.rawContent();
    expect(raw, isNot(contains('SECRET')));
  });

  test('a conflict and a decision about the person, parked, come blank', () async {
    final (a, z) = await pair();
    await a.setColumns('people', 'person-1', {'notes': 'SECRET-A'});
    await a.sync(relay);
    await z.setColumns('people', 'person-1', {'notes': 'SECRET-Z'});
    await z.sync(nowhere);
    await z.sync(relay);
    final conflict = (await z.conflictsOf(OcptSyncConflictKind.fieldOverwritten)).single;
    await z.decide(conflict.id, OcptConflictChoice.keep);
    await writeRoleApart(z);
    await z.insertRow(
      z.database.ocptRoleCandidatesTable,
      'cand-person-1',
      OcptRoleCandidatesTableCompanion.insert(
        id: 'cand-person-1',
        roleId: 'role-new',
        personId: 'person-1',
      ),
    );
    await z.sync(relay);
    await z.setColumns('locations', 'loc-1', {'notes': 'later note of Z'});
    await z.sync(relay);
    await a.sync(relay);
    expect(await a.database.select(a.database.ocptSyncParkedChangesetsTable).get(), isNotEmpty);

    await a.erasePerson('person-1');
    final parked = await a.database.select(a.database.ocptSyncParkedChangesetsTable).get();
    for (final row in parked) {
      expect(String.fromCharCodes(row.payload), isNot(contains('SECRET')));
    }
    await a.sync(extra, relayId: 'relay-extra');

    expect(await a.database.select(a.database.ocptSyncParkedChangesetsTable).get(), isEmpty);
    expect(await a.read('locations', 'loc-1', 'notes'), 'later note of Z');
    final decisions = await a.database.select(a.database.ocptSyncConflictDecisionsTable).get();
    expect(decisions.where((row) => !row.isDeleted), isEmpty);
    expect(await a.read('role_candidates', 'cand-person-1', 'is_deleted'), 1);
    await expectConverged(a, z);
  });
}
