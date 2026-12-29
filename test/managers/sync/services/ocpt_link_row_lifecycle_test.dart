// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_scene_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the scenarios of the life of a link row around the engine: a package, a duplicated file,
/// an undone removal, an erasure, and a short value two people typed.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_link_life_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<OcptSyncReplica> first() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertRow(
      a.database.ocptScenesTable,
      'scene-1',
      OcptScenesTableCompanion.insert(
        id: 'scene-1',
        screenplayId: ocptSyncReplicaScreenplayId,
        position: 0,
        heading: 'INT. HOUSE - DAY',
        charStart: 0,
        charEnd: 10,
      ),
    );
    await a.insertRow(
      a.database.ocptElementsTable,
      'el-1',
      OcptElementsTableCompanion.insert(
        id: 'el-1',
        category: OcptElementCategory.prop,
        name: 'Knife',
        sourceKind: OcptElementSourceKind.owned,
      ),
    );
    await a.insertRow(
      a.database.ocptRolesTable,
      'role-1',
      OcptRolesTableCompanion.insert(id: 'role-1', name: 'BOB', kind: OcptRoleKind.speaking),
    );
    await a.insertPerson('person-2');
    await a.sync(relay);

    return a;
  }

  Future<List<OcptSyncReplica>> shared() async {
    final a = await first();
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return [a, b];
  }

  Future<String?> addElement(OcptSyncReplica r, {String quantity = ''}) =>
      OcptElementsSceneLinkOps.addSceneElement(
        deviceId: () async => r.deviceId,
        database: r.database,
        sceneId: 'scene-1',
        elementId: 'el-1',
        quantity: quantity,
      );

  Future<int> floorCount(OcptProjectDatabase database) async =>
      (await database
              .customSelect('SELECT COUNT(*) AS n FROM row_field_versions WHERE version = 0')
              .getSingle())
          .read<int>('n');

  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  test(
    'a package carries the link and its floor, and the pair is found again after import',
    () async {
      final a = await first();
      final id = await addElement(a, quantity: '2');
      final floors = await floorCount(a.database);
      expect(floors, greaterThan(0));
      final source = await a.copyTo('device-b', File('${tempDir.path}/movie.ocpt'));
      await source.close();

      final packagePath = p.join(tempDir.path, 'movie.ocptpkg');
      const service = OcptProjectPackageService(logger: SilentLogger());
      await service.writePackage(
        deviceId: 'test-device',
        projectFilePath: p.join(tempDir.path, 'movie.ocpt'),
        packageFilePath: packagePath,
        projectName: 'Movie',
        appVersion: '0.1.0',
        exportedAt: DateTime.utc(2026),
        joinedProjects: const OcptJoinedProjects([]),
      );
      final imported = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: Directory('${tempDir.path}/imports').path,
      );
      final copy = OcptSyncReplica(
        'device-c',
        OcptProjectDatabase.alongsideAnother(File(imported.value!.projectFilePath)),
      );
      replicas.add(copy);

      expect(await floorCount(copy.database), floors);
      expect(await addElement(copy), id);
      expect(await copy.read('scene_elements', id!, 'quantity'), '2');
      final rows = await copy.database.customSelect('SELECT id FROM scene_elements').get();
      expect(rows, hasLength(1));
    },
  );

  test(
    'a duplicated file keeps the floors, and what was typed on it wins over the original',
    () async {
      final a = await first();
      await addElement(a);
      final duplicate = await a.copyTo('device-b', File('${tempDir.path}/copy.ocpt'));
      replicas.add(duplicate);

      expect(await floorCount(duplicate.database), await floorCount(a.database));
      final id = await addElement(duplicate);
      await OcptElementsSceneLinkOps.updateSceneElement(
        deviceId: () async => duplicate.deviceId,
        database: duplicate.database,
        id: id!,
        quantity: const Value('4'),
      );
      await settle([a, duplicate]);

      for (final replica in [a, duplicate]) {
        expect(await replica.read('scene_elements', id, 'quantity'), '4', reason: replica.deviceId);
      }
    },
  );

  test('a removal undone brings the same row back with what was typed', () async {
    final all = await shared();
    final id = await addElement(all[0], quantity: '3');
    await OcptElementsSceneLinkOps.removeSceneElement(
      deviceId: () async => 'device-a',
      database: all[0].database,
      id: id!,
    );
    expect(await addElement(all[0]), id);
    await addElement(all[1]);
    await settle(all);

    for (final replica in all) {
      expect(await replica.read('scene_elements', id, 'is_deleted'), 0, reason: replica.deviceId);
      expect(await replica.read('scene_elements', id, 'quantity'), '3', reason: replica.deviceId);
    }
  });

  test('erasing a person leaves their candidacy rows tombstoned on every replica', () async {
    final all = await shared();
    final service = OcptRoleCandidatesService(
      logger: const SilentLogger(),
      deviceId: () async => 'device-a',
    );
    await service
        .addCandidate(database: all[0].database, roleId: 'role-1', personId: 'person-2')
        .okOrFail;
    await addElement(all[1]);
    await settle(all);

    await all[0].erasePerson('person-2');
    await settle(all);

    for (final replica in all) {
      final live = await replica.database
          .customSelect(
            "SELECT id FROM role_candidates WHERE person_id = 'person-2' "
            'AND is_deleted = 0',
          )
          .get();
      expect(live, isEmpty, reason: replica.deviceId);
      final told = [
        for (final row in await replica.conflicts()) '${row.winnerText}${row.loserText}',
      ].join();
      expect(told, isNot(contains('person-2')), reason: replica.deviceId);
    }
  });

  test('two short values typed at creation leave one value and one journal entry', () async {
    final all = await shared();
    await addElement(all[0], quantity: '2');
    await addElement(all[1], quantity: '5');
    await settle(all);

    final values = <String?>{};
    for (final replica in all) {
      final id = (await replica.database.customSelect('SELECT id FROM scene_elements').getSingle())
          .read<String>('id');
      values.add(await replica.read('scene_elements', id, 'quantity') as String?);
      final journal = await replica.conflictsOf(OcptSyncConflictKind.fieldJournal);
      expect(journal, hasLength(1), reason: replica.deviceId);
      expect({journal.single.winnerText, journal.single.loserText}, {'"2"', '"5"'});
    }
    expect(values, hasLength(1));
    expect(values.single, anyOf('2', '5'));
  });
}
