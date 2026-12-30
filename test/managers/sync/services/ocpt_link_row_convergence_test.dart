// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_breakdown_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_role_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_scene_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_set_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_production_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_convocations_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_rows.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the scenarios of a link row two replicas create apart.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_link_rows_');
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

  /// Two replicas sharing a project holding every parent row a link needs.
  Future<List<OcptSyncReplica>> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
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
    await a.insertLocation('loc-1');
    await a.insertRow(
      a.database.ocptSetsTable,
      'set-1',
      OcptSetsTableCompanion.insert(id: 'set-1', locationId: 'loc-1', name: 'Kitchen'),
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
      OcptRolesTableCompanion.insert(id: 'role-1', name: 'ANNE', kind: OcptRoleKind.speaking),
    );
    await a.insertPerson('person-1');
    await a.insertDay('day-1');
    await a.insertSlot('slot-1', 'day-1');
    await a.insertRow(
      a.database.ocptShootingDayBlocksTable,
      'block-1',
      OcptShootingDayBlocksTableCompanion.insert(
        id: 'block-1',
        shootingDayId: 'day-1',
        slotId: 'slot-1',
        kind: const Value(OcptShootingBlockKind.audition),
      ),
    );
    await a.insertRow(
      a.database.ocptRoleCandidatesTable,
      'cand-1',
      OcptRoleCandidatesTableCompanion.insert(id: 'cand-1', roleId: 'role-1', personId: 'person-1'),
    );
    await a.insertRow(
      a.database.ocptTasksTable,
      'task-1',
      OcptTasksTableCompanion.insert(
        id: 'task-1',
        startDate: DateTime.utc(2026, 4),
        deadline: DateTime.utc(2026, 4, 12),
      ),
    );
    await a.sync(relay);
    final copy = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(copy);
    await copy.sync(relay);

    return [a, copy];
  }

  /// A creation of a link, by name: what a replica does with its own services.
  final creations = <String, (String, Future<String?> Function(OcptSyncReplica, String))>{
    'scene_sets': (
      'scene_sets',
      (r, _) => OcptLocationsSetOps.assignSceneToSet(
        deviceId: () async => r.deviceId,
        database: r.database,
        sceneId: 'scene-1',
        setId: 'set-1',
      ),
    ),
    'scene_elements': (
      'scene_elements',
      (r, note) => OcptElementsSceneLinkOps.addSceneElement(
        deviceId: () async => r.deviceId,
        database: r.database,
        sceneId: 'scene-1',
        elementId: 'el-1',
        notes: note,
      ),
    ),
    'role_elements': (
      'role_elements',
      (r, note) => OcptElementsRoleLinkOps.addRoleElement(
        deviceId: () async => r.deviceId,
        database: r.database,
        roleId: 'role-1',
        elementId: 'el-1',
        notes: note,
      ),
    ),
    'role_candidates': (
      'role_candidates',
      (r, _) async => OcptRoleCandidatesService(
        logger: const SilentLogger(),
        deviceId: () async => r.deviceId,
      ).addCandidate(database: r.database, roleId: 'role-1', personId: 'person-2').valueOrFail,
    ),
    'shooting_slot_cast': (
      'shooting_slot_cast',
      (r, note) => OcptScheduleConvocationsOps.addSlotCastRole(
        deviceId: () async => r.deviceId,
        database: r.database,
        slotId: 'slot-1',
        roleId: 'role-1',
        notes: note,
      ),
    ),
    'shooting_block_candidates': (
      'shooting_block_candidates',
      (r, note) => OcptScheduleConvocationsOps.addBlockCandidate(
        deviceId: () async => r.deviceId,
        database: r.database,
        blockId: 'block-1',
        roleCandidateId: 'cand-1',
        notes: note,
      ),
    ),
    'task_assignees': (
      'task_assignees',
      (r, _) async {
        await OcptProductionService(
          logger: const SilentLogger(),
          deviceId: () async => r.deviceId,
        ).assignPerson(database: r.database, taskId: 'task-1', personId: 'person-1').okOrFail;

        return ocptDeterministicLinkId(
          tableName: 'task_assignees',
          parentIds: ['task-1', 'person-1'],
        );
      },
    ),
    'scene_breakdowns': (
      'scene_breakdowns',
      (r, note) async {
        Future<String> id() async => r.deviceId;
        final locations = OcptLocationsService(
          logger: const SilentLogger(),
          assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: id),
          floorPlanService: OcptFloorPlanService(
            logger: const SilentLogger(),
            assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: id),
            deviceId: id,
            joinedProjects: _noneJoined,
          ),
          deviceId: id,
          joinedProjects: _noneJoined,
        );
        await OcptBreakdownService(
              logger: const SilentLogger(),
              elementsService: OcptElementsService(
                logger: const SilentLogger(),
                assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: id),
                deviceId: id,
                joinedProjects: _noneJoined,
              ),
              locationsService: locations,
              deviceId: id,
            )
            .updateSceneBreakdown(database: r.database, sceneId: 'scene-1', notes: Value(note))
            .okOrFail;

        return null;
      },
    ),
  };

  Future<List<String>> idsOf(OcptSyncReplica replica, String table) async => [
    for (final row
        in await replica.database
            .customSelect(
              'SELECT id FROM $table WHERE is_deleted = 0 '
              "${table == 'role_candidates' ? "AND person_id = 'person-2' " : ''}ORDER BY id",
            )
            .get())
      row.read<String>('id'),
  ];

  for (final entry in creations.entries) {
    final table = entry.key;
    final create = entry.value.$2;

    test('$table: two replicas creating the same link end up with one row', () async {
      final all = await shared();
      await all[0].insertPerson('person-2');
      await all[0].sync(relay);
      await all[1].sync(relay);
      await create(all[0], 'from A');
      await create(all[1], 'from B');
      await settle(all);

      final idsA = await idsOf(all[0], table);
      expect(idsA, hasLength(1), reason: 'a double row');
      expect(await idsOf(all[1], table), idsA);
    });

    test('$table: the same link created twice on one replica stays one row', () async {
      final all = await shared();
      await all[0].insertPerson('person-2');
      final first = await create(all[0], 'x');
      final second = await create(all[0], 'x');

      expect(second, first);
      expect(await idsOf(all[0], table), hasLength(1));
    });
  }

  test('two different long notes of the same link raise one conflict, the same on both', () async {
    final all = await shared();
    await creations['scene_elements']!.$2(all[0], 'the knife is rusty');
    await creations['scene_elements']!.$2(all[1], 'the knife is new and shiny');
    await settle(all);

    final conflicts = await all[0].conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(conflicts, hasLength(1));
    expect(
      {
        for (final c in conflicts) ...{all[0].winnerValue(c), all[0].loserValue(c)},
      },
      {'the knife is rusty', 'the knife is new and shiny'},
    );
    await expectSameConflicts(all);
  });

  test('two people put on a task by two replicas are both on it', () async {
    final all = await shared();
    await all[0].insertPerson('person-2');
    await all[0].sync(relay);
    await all[1].sync(relay);
    for (final (replica, person) in [(all[0], 'person-1'), (all[1], 'person-2')]) {
      await OcptProductionService(
        logger: const SilentLogger(),
        deviceId: () async => replica.deviceId,
      ).assignPerson(database: replica.database, taskId: 'task-1', personId: person).okOrFail;
    }
    await settle(all);

    expect(await idsOf(all[0], 'task_assignees'), hasLength(2));
    expect(await idsOf(all[1], 'task_assignees'), await idsOf(all[0], 'task_assignees'));
  });

  test('two identical creations raise nothing', () async {
    final all = await shared();
    await creations['scene_elements']!.$2(all[0], 'same');
    await creations['scene_elements']!.$2(all[1], 'same');
    await settle(all);

    expect(await all[0].conflicts(), isEmpty);
    expect(await all[1].conflicts(), isEmpty);
  });

  test('a link created apart from a random-id twin is reused, not doubled', () async {
    final all = await shared();
    // An older build created the row of scene-1 / set-1 under a random id.
    await all[0].insertRow(
      all[0].database.ocptSceneSetsTable,
      'random-id',
      OcptSceneSetsTableCompanion.insert(id: 'random-id', sceneId: 'scene-1', setId: 'set-1'),
    );
    final id = await creations['scene_sets']!.$2(all[0], '');

    expect(id, 'random-id');
    expect(await idsOf(all[0], 'scene_sets'), ['random-id']);
  });

  test('a tombstoned deterministic link is revived, not doubled', () async {
    final all = await shared();
    final id = (await creations['scene_sets']!.$2(all[0], ''))!;
    await all[0].deleteRow('scene_sets', id);
    final again = await creations['scene_sets']!.$2(all[0], '');

    expect(again, id);
    expect(await idsOf(all[0], 'scene_sets'), [id]);
  });

  test('a restored version and a link created again are one row', () async {
    final all = await shared();
    await all[0].insertProjectInfo();
    final id = (await creations['scene_sets']!.$2(all[0], ''))!;
    final version = await all[0].createVersion('with the link');
    await all[0].deleteRow('scene_sets', id);

    await all[0].restoreVersion(version);
    final again = await creations['scene_sets']!.$2(all[0], '');

    expect(again, id);
    expect(await idsOf(all[0], 'scene_sets'), [id]);
  });

  group('an older build left two live rows for one pair', () {
    Future<OcptSyncReplica> withTwins() async {
      final all = await shared();
      final a = all[0];
      for (final id in ['twin-b', 'twin-a']) {
        await a.insertRow(
          a.database.ocptSceneElementsTable,
          id,
          OcptSceneElementsTableCompanion.insert(
            id: id,
            sceneId: 'scene-1',
            elementId: 'el-1',
            notes: Value('notes of $id'),
          ),
        );
        await a.insertRow(
          a.database.ocptSceneBreakdownsTable,
          'bd-$id',
          OcptSceneBreakdownsTableCompanion.insert(
            id: 'bd-$id',
            sceneId: 'scene-1',
            notes: Value('notes of $id'),
          ),
        );
        await a.insertRow(
          a.database.ocptShootingSlotCastTable,
          'cast-$id',
          OcptShootingSlotCastTableCompanion.insert(
            id: 'cast-$id',
            slotId: 'slot-1',
            roleId: 'role-1',
          ),
        );
      }

      return a;
    }

    test('the scene sees the element once, through the lowest id', () async {
      final a = await withTwins();
      final rows = await OcptElementsSceneLinkOps.sceneElementsOfScene(
        database: a.database,
        sceneId: 'scene-1',
      );

      expect([for (final row in rows) row.id], ['twin-a']);
      final props = await OcptElementsSceneLinkOps.propsOfScene(
        database: a.database,
        sceneId: 'scene-1',
      );
      expect(props, hasLength(1));
    });

    test('an adding of the pair answers the lowest id and writes nothing', () async {
      final a = await withTwins();
      final id = await creations['scene_elements']!.$2(a, 'again');

      expect(id, 'twin-a');
      expect(await a.read('scene_elements', 'twin-a', 'notes'), 'notes of twin-a');
    });

    test('a write to the breakdown of the scene goes to the lowest id', () async {
      final a = await withTwins();
      await creations['scene_breakdowns']!.$2(a, 'edited');

      expect(await a.read('scene_breakdowns', 'bd-twin-a', 'notes'), 'edited');
      expect(await a.read('scene_breakdowns', 'bd-twin-b', 'notes'), 'notes of twin-b');
    });

    test('the cast of the slot lists the role once', () async {
      final a = await withTwins();
      final rows = await OcptScheduleRows.liveCastRowsOfSlot(
        database: a.database,
        slotId: 'slot-1',
      );

      expect([for (final row in rows) row.id], ['cast-twin-a']);
    });

    test('removing a scene from a set takes every twin, and does not throw', () async {
      final a = await withTwins();
      for (final id in ['set-twin-b', 'set-twin-a']) {
        await a.insertRow(
          a.database.ocptSceneSetsTable,
          id,
          OcptSceneSetsTableCompanion.insert(id: id, sceneId: 'scene-1', setId: 'set-1'),
        );
      }
      await OcptLocationsSetOps.removeSceneFromSet(
        deviceId: () async => a.deviceId,
        database: a.database,
        sceneId: 'scene-1',
        setId: 'set-1',
      );

      expect(await idsOf(a, 'scene_sets'), isEmpty);
    });
    test('removing a link by its id takes its twins, and does not throw', () async {
      final a = await withTwins();
      await OcptElementsSceneLinkOps.removeSceneElement(
        deviceId: () async => a.deviceId,
        database: a.database,
        id: 'twin-a',
      );
      await OcptScheduleConvocationsOps.removeSlotCastRole(
        deviceId: () async => a.deviceId,
        database: a.database,
        castRoleId: 'cast-twin-a',
      );

      expect(await idsOf(a, 'scene_elements'), isEmpty);
      expect(await idsOf(a, 'shooting_slot_cast'), isEmpty);
    });
  });
}
