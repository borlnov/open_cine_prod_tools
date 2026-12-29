// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_production_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of bringing back an object one of whose links names a person deleted since.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_lift_owner_');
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

  /// A replica holding the people `p1` and `p2`, and what [seed] adds, then a copy of it.
  Future<(OcptSyncReplica, OcptSyncReplica)> shared(
    Future<void> Function(OcptSyncReplica a) seed,
  ) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertPerson('p1');
    await a.insertPerson('p2');
    await seed(a);
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return (a, b);
  }

  /// The id of the card of an edit that met a delete, on [replica].
  Future<String> cardOf(OcptSyncReplica replica) async =>
      (await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete)).single.id;

  test('a task comes back without the assignment of a person deleted since', () async {
    OcptProductionService productionOf(OcptSyncReplica replica) =>
        OcptProductionService(logger: const SilentLogger(), deviceId: () async => replica.deviceId);
    late String taskId;
    final (a, b) = await shared((a) async {
      taskId = await productionOf(a)
          .createTask(
            database: a.database,
            title: 'Scout',
            startDate: DateTime.utc(2026, 3, 10),
            deadline: DateTime.utc(2026, 3, 20),
          )
          .valueOrFail;
      for (final person in ['p1', 'p2']) {
        await productionOf(a)
            .assignPerson(database: a.database, taskId: taskId, personId: person)
            .okOrFail;
      }
    });
    await productionOf(a).deleteTask(database: a.database, taskId: taskId).okOrFail;
    await b.setColumns('tasks', taskId, {'description': 'keep me'});
    await settle([a, b]);
    await a.erasePerson('p1');
    await settle([a, b]);

    expect(
      await b.decide(await cardOf(b), OcptConflictChoice.restore),
      OcptConflictResolveOutcome.resolved,
    );
    await settle([a, b]);

    for (final replica in [a, b]) {
      expect(await replica.read('tasks', taskId, 'is_deleted'), 0, reason: replica.deviceId);
      expect(await replica.read('tasks', taskId, 'description'), 'keep me');
      final plan = await productionOf(replica).loadPlan(database: replica.database).valueOrFail;
      expect(plan.tasks.single.assigneeIds, ['p2'], reason: replica.deviceId);
      expect((await replica.fieldConflicts()).conflicts.single.isOpen, isFalse);
    }
    await expectSameConflicts([a, b]);
  });

  test('a role comes back without the candidacy of a person deleted since', () async {
    final (a, b) = await shared((a) async {
      await a.insertRow(
        a.database.ocptRolesTable,
        'role-1',
        OcptRolesTableCompanion.insert(id: 'role-1', name: 'ANNE', kind: OcptRoleKind.speaking),
      );
      for (final (id, person) in [('rc-1', 'p1'), ('rc-2', 'p2')]) {
        await a.insertRow(
          a.database.ocptRoleCandidatesTable,
          id,
          OcptRoleCandidatesTableCompanion.insert(id: id, roleId: 'role-1', personId: person),
        );
      }
    });
    await a.deleteRowsTogether([
      ('roles', 'role-1'),
      ('role_candidates', 'rc-1'),
      ('role_candidates', 'rc-2'),
    ]);
    await b.setColumns('roles', 'role-1', {'name': 'ANNA'});
    await settle([a, b]);
    await a.erasePerson('p1');
    await settle([a, b]);

    expect(
      await b.decide(await cardOf(b), OcptConflictChoice.restore),
      OcptConflictResolveOutcome.resolved,
    );
    await settle([a, b]);

    for (final replica in [a, b]) {
      expect(await replica.read('roles', 'role-1', 'is_deleted'), 0, reason: replica.deviceId);
      expect(await replica.read('role_candidates', 'rc-1', 'is_deleted'), 1);
      expect(await replica.read('role_candidates', 'rc-2', 'is_deleted'), 0);
      expect((await replica.fieldConflicts()).conflicts.single.isOpen, isFalse);
    }
    await expectSameConflicts([a, b]);
  });
}
