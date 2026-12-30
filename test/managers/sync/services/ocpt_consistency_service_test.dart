// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_consistency_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_consistency_report.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_day_part_slot.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the scenarios of the alerts of consistency two replicas see.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_consistency_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  OcptConsistencyService serviceOf(OcptSyncReplica replica) {
    Future<String> id() async => replica.deviceId;
    final assets = OcptAssetsService(logger: const SilentLogger(), deviceId: id);

    return OcptConsistencyService(
      logger: const SilentLogger(),
      deviceId: id,
      roleIndexService: OcptRoleIndexService(
        logger: const SilentLogger(),
        elementsService: OcptElementsService(
          logger: const SilentLogger(),
          assetsService: assets,
          deviceId: id,
          joinedProjects: _noneJoined,
        ),
        roleCandidatesService: OcptRoleCandidatesService(
          logger: const SilentLogger(),
          deviceId: id,
        ),
        deviceId: id,
      ),
    );
  }

  Future<OcptConsistencyReport> report(OcptSyncReplica replica) async =>
      (await serviceOf(replica).load(database: replica.database).valueOrFail)!;

  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  Future<List<OcptSyncReplica>> shared({bool isPaired = true}) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);
    if (isPaired) {
      for (final replica in [a, b]) {
        await replica.database.customStatement(
          "INSERT INTO sync_pairings (project_id, relay_base_url) VALUES ('p', 'http://relay')",
        );
      }
    }

    return [a, b];
  }

  Future<void> addPerson(OcptSyncReplica replica, String id, {String email = ''}) =>
      replica.insertRow(
        replica.database.ocptPeopleTable,
        id,
        OcptPeopleTableCompanion.insert(
          id: id,
          firstName: const Value('Anne'),
          lastName: const Value('Dupont'),
          email: Value(email),
        ),
      );

  test('the same person added by two devices is one alert on both, never repaired', () async {
    final all = await shared();
    await addPerson(all[0], 'p-a');
    await addPerson(all[1], 'p-b');
    await settle(all);

    for (final replica in all) {
      final alerts = (await report(replica)).alerts;
      expect(alerts, hasLength(1));
      expect(alerts.single.rule, OcptConsistencyRule.duplicatePerson);
      expect(alerts.single.rows, [('people', 'p-a'), ('people', 'p-b')]);
      expect(await replica.read('people', 'p-a', 'is_deleted'), 0);
      expect(await replica.read('people', 'p-b', 'is_deleted'), 0);
    }
    expect((await report(all[0])).alerts.single.key, (await report(all[1])).alerts.single.key);
    expect((await report(all[0])).countsByMode.keys, isNotEmpty);
  });

  test(
    'a report tells who created each row and the values compared, and that it is paired',
    () async {
      final all = await shared();
      await addPerson(all[0], 'p-a', email: 'anne@example.org');
      await addPerson(all[1], 'p-b');
      await settle(all);

      final read = await report(all[0]);
      expect(read.isPaired, isTrue);
      expect(read.currencyCode, 'EUR');
      expect(read.details['people/p-a']?.creatorDeviceId, 'device-a');
      expect(read.details['people/p-b']?.creatorDeviceId, 'device-b');
      expect(read.details['people/p-a']?.fields['email'], 'anne@example.org');
      expect(read.details['people/p-b']?.fields['lastName'], 'Dupont');
    },
  );

  test('a project that is not paired has no alert', () async {
    final all = await shared(isPaired: false);
    await addPerson(all[0], 'p-a');
    await addPerson(all[1], 'p-b');
    await settle(all);

    expect((await report(all[0])).alerts, isEmpty);
    expect((await report(all[0])).isPaired, isFalse);
  });

  test('a person made twice by one device is no alert', () async {
    final all = await shared();
    await addPerson(all[0], 'p-1');
    await addPerson(all[0], 'p-2');
    await settle(all);

    expect((await report(all[1])).alerts, isEmpty);
  });

  test(
    'dismissing reaches the other replica, and the alert comes back when a row changes',
    () async {
      final all = await shared();
      await addPerson(all[0], 'p-a');
      await addPerson(all[1], 'p-b');
      await settle(all);
      final key = (await report(all[0])).alerts.single.key;

      await serviceOf(all[0]).dismiss(database: all[0].database, alertKey: key).okOrFail;
      await settle(all);
      expect((await report(all[0])).alerts, isEmpty);
      expect((await report(all[1])).alerts, isEmpty);

      await all[0].setColumns('people', 'p-a', {'email': 'anne@x.org'});
      await settle(all);
      for (final replica in all) {
        expect((await report(replica)).alerts, hasLength(1), reason: replica.deviceId);
      }
    },
  );

  test('a key keeps no name nor id of the people in clear', () async {
    final all = await shared();
    await addPerson(all[0], 'p-a');
    await addPerson(all[1], 'p-b');
    await settle(all);
    await serviceOf(all[0])
        .dismiss(database: all[0].database, alertKey: (await report(all[0])).alerts.single.key)
        .okOrFail;

    final stored = await all[0].database
        .customSelect('SELECT alert_key FROM dismissed_alerts')
        .get();
    expect(stored.single.read<String>('alert_key'), isNot(contains('p-a')));
    expect(stored.single.read<String>('alert_key'), isNot(contains('Dupont')));
  });

  test('the fingerprint moves with the rows the rules read and with nothing else', () async {
    final all = await shared();
    final service = serviceOf(all[0]);
    final first = await service.readFingerprint(database: all[0].database).valueOrFail;

    await all[0].insertShot('shot-9');
    expect(await service.readFingerprint(database: all[0].database).valueOrFail, first);
    final unchanged = await service.load(database: all[0].database, knownFingerprint: first);
    expect(unchanged.status.isSuccess, isTrue);
    expect(unchanged.value, isNull);

    await addPerson(all[0], 'p-a');
    final second = await service.readFingerprint(database: all[0].database).valueOrFail;
    expect(second, isNot(first));
    await all[0].setColumns('people', 'p-a', {'notes': 'x'});
    expect(await service.readFingerprint(database: all[0].database).valueOrFail, isNot(second));
  });

  test('two hand-made roles are merged through the existing merge, and nothing else is', () async {
    final all = await shared();
    for (final (replica, id) in [(all[0], 'r-a'), (all[1], 'r-b')]) {
      await replica.insertRow(
        replica.database.ocptRolesTable,
        id,
        OcptRolesTableCompanion.insert(id: id, name: 'Le Boucher', kind: OcptRoleKind.silent),
      );
    }
    await settle(all);
    final alert = (await report(all[0])).alerts.single;
    expect(alert.rule, OcptConsistencyRule.duplicateRole);

    final outcome = await serviceOf(all[0])
        .mergeRoles(database: all[0].database, keptRoleId: 'r-a', mergedRoleId: 'r-b')
        .valueOrFail;
    await settle(all);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await all[1].read('roles', 'r-b', 'is_deleted'), 1);
    expect(await all[1].read('roles', 'r-a', 'is_deleted'), 0);
    expect((await report(all[1])).alerts, isEmpty);
    expect(
      await serviceOf(all[0])
          .mergeRoles(database: all[0].database, keptRoleId: 'r-a', mergedRoleId: 'r-a')
          .valueOrFail,
      OcptConflictResolveOutcome.nothingToResolve,
    );
  });

  test('a contradiction a merge made is an alert: an entry with a debit and a credit', () async {
    final all = await shared();
    await all[0].database.customStatement(
      "INSERT INTO budget_entries (id, sort_key, is_deleted, date, label, debit_cents, "
      "credit_cents) VALUES ('e1', 'a', 0, 0, 'x', 100, 50)",
    );

    final alerts = (await report(all[0])).alerts;
    expect(alerts.map((alert) => alert.rule), [OcptConsistencyRule.entryDebitAndCredit]);
  });

  test('a window that ends before it starts is an alert, told by its two days', () async {
    final all = await shared();
    await addPerson(all[0], 'p-a');
    await all[0].insertRow(
      all[0].database.ocptPersonUnavailabilitiesTable,
      'u-1',
      OcptPersonUnavailabilitiesTableCompanion.insert(
        id: 'u-1',
        personId: 'p-a',
        startDate: DateTime.utc(2026, 3, 18),
        endDate: DateTime.utc(2026, 3, 15),
        slot: const Value(OcptDayPartSlot.fullDay),
      ),
    );
    await settle(all);

    final read = await report(all[1]);
    expect(read.alerts.single.rule, OcptConsistencyRule.windowEndsBeforeStart);
    expect(read.details['person_unavailabilities/u-1']?.fields, {
      'start': '2026-03-18',
      'end': '2026-03-15',
    });
  });

  test('a window has one alert key, whichever offset its days are written with', () async {
    final all = await shared();
    await addPerson(all[0], 'p-a');
    await all[0].insertRow(
      all[0].database.ocptPersonUnavailabilitiesTable,
      'u-1',
      OcptPersonUnavailabilitiesTableCompanion.insert(
        id: 'u-1',
        personId: 'p-a',
        startDate: DateTime.utc(2026, 3, 18),
        endDate: DateTime.utc(2026, 3, 15),
        slot: const Value(OcptDayPartSlot.fullDay),
      ),
    );
    final keys = <String>{};
    for (final offset in ['+01:00', '-05:00']) {
      await all[0].setColumns('person_unavailabilities', 'u-1', {
        'start_date': '2026-03-18T00:00:00.000 $offset',
        'end_date': '2026-03-15T00:00:00.000 $offset',
      });
      keys.add((await report(all[0])).alerts.single.key);
    }

    expect(keys, hasLength(1));
  });

  test('erasing a person drops the dismissals about them, on every replica', () async {
    final all = await shared();
    await addPerson(all[0], 'p-a');
    await addPerson(all[1], 'p-b');
    await settle(all);
    await serviceOf(all[0])
        .dismiss(database: all[0].database, alertKey: (await report(all[0])).alerts.single.key)
        .okOrFail;
    await settle(all);
    for (final replica in all) {
      final tags = await replica.database
          .customSelect('SELECT person_tags FROM dismissed_alerts WHERE is_deleted = 0')
          .get();
      expect(tags, hasLength(1), reason: replica.deviceId);
      expect(tags.single.read<String>('person_tags'), isNot(contains('p-a')));
      expect(tags.single.read<String>('person_tags').split(' '), hasLength(2));
    }

    await all[0].erasePerson('p-a');
    await settle(all);

    for (final replica in all) {
      final live = await replica.database
          .customSelect('SELECT alert_key FROM dismissed_alerts WHERE is_deleted = 0')
          .get();
      expect(live, isEmpty, reason: replica.deviceId);
    }
  });

  test('two roles the text introduced for one character are one alert, merged by hand', () async {
    final all = await shared();
    // Two replicas with different deleted generations of the name each mint a live role.
    for (final (replica, id) in [(all[0], 'gen-1'), (all[1], 'gen-2')]) {
      await replica.insertRow(
        replica.database.ocptRolesTable,
        id,
        OcptRolesTableCompanion.insert(
          id: id,
          name: 'ANNE',
          kind: OcptRoleKind.speaking,
          isFromScreenplay: const Value(true),
        ),
      );
    }
    await all[0].insertRow(
      all[0].database.ocptRolesTable,
      'by-hand',
      OcptRolesTableCompanion.insert(id: 'by-hand', name: 'ANNE', kind: OcptRoleKind.silent),
    );
    await settle(all);

    final alert = (await report(all[0])).alerts.single;
    expect(alert.rule, OcptConsistencyRule.duplicateRole);
    expect(alert.rows, [('roles', 'gen-1'), ('roles', 'gen-2')]);
    expect(
      await serviceOf(all[0])
          .mergeRoles(database: all[0].database, keptRoleId: 'gen-1', mergedRoleId: 'by-hand')
          .valueOrFail,
      OcptConflictResolveOutcome.nothingToResolve,
    );

    final outcome = await serviceOf(all[0])
        .mergeRoles(database: all[0].database, keptRoleId: 'gen-1', mergedRoleId: 'gen-2')
        .valueOrFail;
    await settle(all);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    for (final replica in all) {
      expect(await replica.read('roles', 'gen-2', 'is_deleted'), 1);
      expect((await report(replica)).alerts, isEmpty);
    }
  });
}
