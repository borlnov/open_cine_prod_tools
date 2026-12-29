// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_consistency_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Measure the alerts on a project of the size of a feature film's: 2,000 shots, 500 people, 300
/// scenes.
void main() {
  test('a read of the alerts, and of an unchanged fingerprint, stay cheap at scale', () async {
    final replica = await OcptSyncReplica.first('device-a');
    addTearDown(replica.close);
    final database = replica.database;
    await database.customStatement(
      "INSERT INTO sync_pairings (project_id, relay_base_url) VALUES ('p', 'http://relay')",
    );

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: 'device-a');
      for (var i = 0; i < 300; i++) {
        await database
            .into(database.ocptScenesTable)
            .insert(
              OcptScenesTableCompanion.insert(
                id: 'scene-$i',
                screenplayId: ocptSyncReplicaScreenplayId,
                position: i,
                heading: 'INT. PLACE $i - DAY',
                charStart: 0,
                charEnd: 1,
              ),
            );
      }
      for (var i = 0; i < 2000; i++) {
        await database
            .into(database.ocptShotsTable)
            .insert(
              OcptShotsTableCompanion.insert(
                id: 'shot-$i',
                screenplayId: ocptSyncReplicaScreenplayId,
                position: i,
                sceneId: Value('scene-${i % 300}'),
              ),
            );
      }
      for (var i = 0; i < 500; i++) {
        final person = OcptPeopleTableCompanion.insert(
          id: 'person-$i',
          firstName: Value('First$i'),
          lastName: Value('Last${i % 450}'),
        );
        await database.into(database.ocptPeopleTable).insert(person);
        final row = await (database.select(
          database.ocptPeopleTable,
        )..where((table) => table.id.equals('person-$i'))).getSingle();
        stamps.stampExistingRow(table: database.ocptPeopleTable, rowId: 'person-$i', row: row);
      }
      await stamps.flush(database);
    });

    Future<String> id() async => 'device-a';
    final service = OcptConsistencyService(
      logger: const SilentLogger(),
      deviceId: id,
      roleIndexService: OcptRoleIndexService(
        logger: const SilentLogger(),
        elementsService: OcptElementsService(
          logger: const SilentLogger(),
          assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: id),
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

    final watch = Stopwatch()..start();
    final report = (await service.load(database: database).valueOrFail)!;
    final fullRead = watch.elapsedMilliseconds;
    watch
      ..reset()
      ..start();
    final unchanged = await service.load(database: database, knownFingerprint: report.fingerprint);
    final fingerprintOnly = watch.elapsedMilliseconds;

    // The measure is the point of this test: it is printed for whoever reads the run.
    // ignore: avoid_print
    print('consistency: full read ${fullRead}ms, unchanged fingerprint ${fingerprintOnly}ms');
    expect(report.alerts, isEmpty);
    expect(unchanged.value, isNull);
    expect(fullRead, lessThan(500));
    expect(fingerprintOnly, lessThan(100));
  });
}
