// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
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
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the scenarios of the milestones and tasks two replicas write apart.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_production_');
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

  /// Two replicas holding the task `task-1`, from 10 to 20 March.
  Future<(OcptSyncReplica, OcptSyncReplica)> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertRow(
      a.database.ocptTasksTable,
      'task-1',
      OcptTasksTableCompanion.insert(
        id: 'task-1',
        startDate: DateTime.utc(2026, 3, 10),
        deadline: DateTime.utc(2026, 3, 20),
      ),
    );
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);
    for (final replica in [a, b]) {
      await replica.database.customStatement(
        "INSERT INTO sync_pairings (project_id, relay_base_url) VALUES ('p', 'http://relay')",
      );
    }

    return (a, b);
  }

  Future<OcptConsistencyReport> report(OcptSyncReplica replica) async {
    Future<String> id() async => replica.deviceId;
    final assets = OcptAssetsService(logger: const SilentLogger(), deviceId: id);
    final service = OcptConsistencyService(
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

    return (await service.load(database: replica.database).valueOrFail)!;
  }

  /// A day as the project file stores it.
  String stored(DateTime day) => day.toIso8601String();

  test('two descriptions written apart are one conflict of the production mode', () async {
    final (a, b) = await shared();
    await a.setColumns('tasks', 'task-1', {'description': 'from A'});
    await b.setColumns('tasks', 'task-1', {'description': 'from B'});
    await settle([a, b]);

    final conflicts = await a.fieldConflicts();
    final card = conflicts.conflicts.single;
    expect(card.mode, OcptWorkspaceMode.production);
    expect(card.columnName, 'description');
    await expectSameConflicts([a, b]);
  });

  test('two deadlines written apart are told in the journal of the production mode', () async {
    final (a, b) = await shared();
    await a.setColumns('tasks', 'task-1', {'deadline': stored(DateTime.utc(2026, 3, 22))});
    await b.setColumns('tasks', 'task-1', {'deadline': stored(DateTime.utc(2026, 3, 25))});
    await settle([a, b]);

    final conflict = (await a.conflictsOf(OcptSyncConflictKind.fieldJournal)).single;
    expect(conflict.columnName, 'deadline');
    expect(await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
  });

  test('a start and a deadline moved apart cross: an alert, gone once corrected', () async {
    final (a, b) = await shared();
    await a.setColumns('tasks', 'task-1', {'start_date': stored(DateTime.utc(2026, 3, 18))});
    await b.setColumns('tasks', 'task-1', {'deadline': stored(DateTime.utc(2026, 3, 15))});
    await settle([a, b]);

    for (final replica in [a, b]) {
      final found = await report(replica);
      final alert = found.alerts.single;
      expect(alert.rule, OcptConsistencyRule.windowEndsBeforeStart);
      expect(alert.rows, [('tasks', 'task-1')]);
      expect(alert.modes, {OcptWorkspaceMode.production});
      expect(found.places.values.single.mode, OcptWorkspaceMode.production);
    }

    await a.setColumns('tasks', 'task-1', {'deadline': stored(DateTime.utc(2026, 3, 30))});
    await settle([a, b]);

    expect((await report(b)).alerts, isEmpty);
  });
}
