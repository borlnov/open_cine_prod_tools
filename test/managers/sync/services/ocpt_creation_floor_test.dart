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
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_scene_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_role_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// The text both replicas of the role scenarios save: it introduces one character.
const _text = 'INT. HOUSE - DAY\n\nANNE\nHello.\n';

/// Run the scenarios of a deterministic creation: what a replica says of a column nobody typed in
/// never beats a value somebody typed, whichever clocks the replicas have reached and whichever
/// order they meet in.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_floor_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<List<OcptSyncReplica>> shared({int count = 2}) async {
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
    for (final id in ['person-1', 'person-2']) {
      await a.insertPerson(id);
    }
    await a.sync(relay);
    final all = [a];
    for (var i = 1; i < count; i++) {
      final copy = await a.copyTo(
        'device-${String.fromCharCode(97 + i)}',
        File('${tempDir.path}/$i.ocpt'),
      );
      replicas.add(copy);
      await copy.sync(relay);
      all.add(copy);
    }

    return all;
  }

  /// Make [replica]'s clock far ahead, as a replica that worked long offline.
  Future<void> raiseClock(OcptSyncReplica replica) async {
    for (var i = 0; i < 25; i++) {
      await replica.insertPerson('${replica.deviceId}-filler-$i');
    }
  }

  Future<void> settle(List<OcptSyncReplica> all, {bool reversed = false}) async {
    final order = reversed ? all.reversed.toList() : all;
    for (var round = 0; round < 4; round++) {
      for (final replica in order) {
        await replica.sync(relay);
      }
    }
  }

  OcptBreakdownService breakdownOf(OcptSyncReplica replica) {
    Future<String> id() async => replica.deviceId;
    OcptAssetsService assets() => OcptAssetsService(logger: const SilentLogger(), deviceId: id);

    return OcptBreakdownService(
      logger: const SilentLogger(),
      elementsService: OcptElementsService(
        logger: const SilentLogger(),
        assetsService: assets(),
        deviceId: id,
        joinedProjects: _noneJoined,
      ),
      locationsService: OcptLocationsService(
        logger: const SilentLogger(),
        assetsService: assets(),
        floorPlanService: OcptFloorPlanService(
          logger: const SilentLogger(),
          assetsService: assets(),
          deviceId: id,
          joinedProjects: _noneJoined,
        ),
        deviceId: id,
        joinedProjects: _noneJoined,
      ),
      deviceId: id,
    );
  }

  OcptRoleCandidatesService candidatesOf(OcptSyncReplica replica) => OcptRoleCandidatesService(
    logger: const SilentLogger(),
    deviceId: () async => replica.deviceId,
  );

  Future<void> addElement(OcptSyncReplica r, {String quantity = '', String notes = ''}) =>
      OcptElementsSceneLinkOps.addSceneElement(
        deviceId: () async => r.deviceId,
        database: r.database,
        sceneId: 'scene-1',
        elementId: 'el-1',
        quantity: quantity,
        notes: notes,
      );

  /// The four ways two creations meet: which replica's clock is ahead, and who reads first.
  const variants = [
    (typedIsAhead: true, reversed: false),
    (typedIsAhead: true, reversed: true),
    (typedIsAhead: false, reversed: false),
    (typedIsAhead: false, reversed: true),
  ];

  for (final variant in variants) {
    final label =
        'typed side ${variant.typedIsAhead ? 'ahead' : 'behind'}, '
        '${variant.reversed ? 'defaults read first' : 'typed read first'}';

    test('an element quantity and notes typed at creation beat the defaults ($label)', () async {
      final all = await shared();
      if (variant.typedIsAhead) {
        await raiseClock(all[0]);
      } else {
        await raiseClock(all[1]);
      }
      await addElement(all[0], quantity: '3', notes: 'sharp');
      await addElement(all[1]);
      await settle(all, reversed: variant.reversed);

      for (final replica in all) {
        expect(
          await replica.read('scene_elements', await _idOf(replica, 'scene_elements'), 'quantity'),
          '3',
        );
        expect(
          await replica.read('scene_elements', await _idOf(replica, 'scene_elements'), 'notes'),
          'sharp',
        );
      }
    });

    test('breakdown notes and status typed apart both stay ($label)', () async {
      final all = await shared();
      if (variant.typedIsAhead) {
        await raiseClock(all[0]);
      } else {
        await raiseClock(all[1]);
      }
      await breakdownOf(all[0])
          .updateSceneBreakdown(
            database: all[0].database,
            sceneId: 'scene-1',
            notes: const Value('typed note'),
          )
          .okOrFail;
      await breakdownOf(all[1])
          .updateSceneBreakdown(
            database: all[1].database,
            sceneId: 'scene-1',
            status: const Value(OcptBreakdownSceneStatus.done),
          )
          .okOrFail;
      await settle(all, reversed: variant.reversed);

      for (final replica in all) {
        final id = await _idOf(replica, 'scene_breakdowns');
        expect(await replica.read('scene_breakdowns', id, 'notes'), 'typed note');
        expect(await replica.read('scene_breakdowns', id, 'status'), 'done');
      }
    });

    test('a candidate status, date and notes typed beat a creation ($label)', () async {
      final all = await shared();
      if (variant.typedIsAhead) {
        await raiseClock(all[0]);
      } else {
        await raiseClock(all[1]);
      }
      final id = await candidatesOf(all[0])
          .addCandidate(database: all[0].database, roleId: 'role-1', personId: 'person-2')
          .valueOrFail;
      await candidatesOf(all[0])
          .updateCandidate(
            database: all[0].database,
            candidateId: id,
            auditionedOn: Value(DateTime.utc(2026, 5, 4)),
            notes: const Value('strong audition'),
          )
          .okOrFail;
      await candidatesOf(all[0])
          .setStatus(
            database: all[0].database,
            candidateId: id,
            status: OcptRoleCandidateStatus.shortlisted,
          )
          .okOrFail;
      await candidatesOf(all[1])
          .addCandidate(database: all[1].database, roleId: 'role-1', personId: 'person-2')
          .valueOrFail;
      await settle(all, reversed: variant.reversed);

      for (final replica in all) {
        final row = await replica.database
            .customSelect(
              'SELECT * FROM role_candidates WHERE person_id = ?',
              variables: [const Variable<String>('person-2')],
            )
            .getSingle();
        expect(row.read<String>('status'), 'shortlisted', reason: replica.deviceId);
        expect(row.read<String>('notes'), 'strong audition', reason: replica.deviceId);
        expect(row.readNullable<String>('auditioned_on'), isNotNull, reason: replica.deviceId);
      }
    });

    test('a role of the text keeps its casting, notes and name against a mint ($label)', () async {
      final all = await shared();
      final roleId = ocptDeterministicScreenplayRoleId('ANNE');
      if (variant.typedIsAhead) {
        await raiseClock(all[0]);
      } else {
        await raiseClock(all[1]);
      }
      await all[0].save(_text);
      await all[0].setColumns('roles', roleId, {
        'person_id': 'person-1',
        'casting_notes': 'wants a mezzo',
      });
      await all[1].save(_text);
      await settle(all, reversed: variant.reversed);

      for (final replica in all) {
        expect(
          await replica.read('roles', roleId, 'person_id'),
          'person-1',
          reason: replica.deviceId,
        );
        expect(await replica.read('roles', roleId, 'casting_notes'), 'wants a mezzo');
        final live = await replica.database
            .customSelect("SELECT id FROM roles WHERE name = 'ANNE' AND is_deleted = 0")
            .get();
        expect(live, hasLength(1), reason: replica.deviceId);
      }
    });

    test('a role of the text renamed or deleted is not reverted by a mint ($label)', () async {
      final all = await shared();
      final roleId = ocptDeterministicScreenplayRoleId('ANNE');
      await all[0].save(_text);
      await all[0].setColumns('roles', roleId, {'name': 'ANNA'});
      if (variant.typedIsAhead) {
        await raiseClock(all[0]);
      } else {
        await raiseClock(all[1]);
      }
      await all[1].save(_text);
      await settle(all, reversed: variant.reversed);

      for (final replica in all) {
        expect(await replica.read('roles', roleId, 'name'), 'ANNA', reason: replica.deviceId);
      }
    });
  }

  test('a retained candidate and the cast of the role agree once two castings met', () async {
    for (final variant in variants) {
      final all = await shared();
      await candidatesOf(all[0])
          .addCandidate(database: all[0].database, roleId: 'role-1', personId: 'person-1')
          .okOrFail;
      await candidatesOf(all[1])
          .addCandidate(database: all[1].database, roleId: 'role-1', personId: 'person-2')
          .okOrFail;
      if (variant.typedIsAhead) {
        await raiseClock(all[0]);
      } else {
        await raiseClock(all[1]);
      }
      for (final (replica, person) in [(all[0], 'person-1'), (all[1], 'person-2')]) {
        final id =
            (await replica.database
                    .customSelect(
                      'SELECT id FROM role_candidates WHERE person_id = ?',
                      variables: [Variable<String>(person)],
                    )
                    .getSingle())
                .read<String>('id');
        await candidatesOf(replica)
            .retainCandidate(database: replica.database, candidateId: id)
            .okOrFail;
      }
      await settle(all, reversed: variant.reversed);

      for (final replica in all) {
        final retained = await replica.database
            .customSelect(
              "SELECT person_id FROM role_candidates WHERE role_id = 'role-1' "
              "AND is_deleted = 0 AND status = 'retained'",
            )
            .get();
        final cast = await replica.read('roles', 'role-1', 'person_id');
        final told = [
          for (final row in await replica.conflictsOf(OcptSyncConflictKind.fieldJournal))
            if (row.targetTableName == 'roles' && row.columnName == 'personId') row.loserText,
        ];
        // Every retained candidate is the cast, or the journal tells it is not.
        for (final person in retained.map((row) => row.read<String>('person_id'))) {
          expect(
            person == cast || told.contains('"$person"'),
            isTrue,
            reason: '${replica.deviceId} $variant: $person retained, cast $cast, told $told',
          );
        }
      }
      for (final replica in all) {
        await replica.close();
      }
      replicas.clear();
      await tempDir.delete(recursive: true);
      tempDir = await createRelayDirectory('ocpt_floor_');
      relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
    }
  });

  for (final variant in variants) {
    test('the floors of a row follow the winner of its id, and the dumps are equal '
        '(${variant.typedIsAhead ? 'A ahead' : 'B ahead'}, '
        '${variant.reversed ? 'B first' : 'A first'})', () async {
      final all = await shared();
      // A holds one more role, not shared yet, so that each mint computes another sort key.
      await all[0].insertRow(
        all[0].database.ocptRolesTable,
        'role-extra',
        OcptRolesTableCompanion.insert(
          id: 'role-extra',
          name: 'EXTRA',
          kind: OcptRoleKind.silent,
          sortKey: const Value('z'),
        ),
      );
      await raiseClock(variant.typedIsAhead ? all[0] : all[1]);
      for (final replica in all) {
        await replica.save(_text);
      }
      // One reads the other's mint before it has pushed its own: its id stamp may lose there.
      final first = variant.reversed ? all[1] : all[0];
      final second = variant.reversed ? all[0] : all[1];
      await first.sync(relay);
      final pulled = await second.changesetService.pullAndApply(
        database: second.database,
        storage: relay,
        relayId: 'relay-1',
      );
      expect(pulled.status.isSuccess, isTrue);
      await settle(all, reversed: variant.reversed);

      final roleId = ocptDeterministicScreenplayRoleId('ANNE');
      final keys = {for (final replica in all) await replica.read('roles', roleId, 'sort_key')};
      expect(keys, hasLength(1));
      final sent = await relayChangesetCount(relay);
      await settle(all);
      expect(await relayChangesetCount(relay), sent);
    });
  }

  test('a recast by hand and a retained candidate of one device raise no journal entry', () async {
    final all = await shared();
    final id = await candidatesOf(all[0])
        .addCandidate(database: all[0].database, roleId: 'role-1', personId: 'person-1')
        .valueOrFail;
    await candidatesOf(all[0]).retainCandidate(database: all[0].database, candidateId: id).okOrFail;
    await settle(all);
    await all[1].setColumns('roles', 'role-1', {'person_id': 'person-2'});
    await settle(all);

    for (final replica in all) {
      expect(await replica.conflictsOf(OcptSyncConflictKind.fieldJournal), isEmpty);
    }
  });

  test('a deleted role of the text is not brought back by a mint of a replica far ahead', () async {
    final all = await shared();
    final roleId = ocptDeterministicScreenplayRoleId('ANNE');
    await all[0].save(_text);
    await all[0].sync(relay);
    await all[0].deleteRow('roles', roleId);
    await raiseClock(all[1]);
    await all[1].save(_text);
    await settle(all);

    for (final replica in all) {
      expect(await replica.read('roles', roleId, 'is_deleted'), 1, reason: replica.deviceId);
    }
  });

  test(
    'three replicas, one offline for long with a high clock, converge on what was typed',
    () async {
      final all = await shared(count: 3);
      await raiseClock(all[2]);
      await addElement(all[0], quantity: '2', notes: 'from a');
      await addElement(all[1]);
      await addElement(all[2]);
      await all[2].sync(relay);
      await all[1].sync(relay);
      await settle(all);

      for (final replica in all) {
        final id = await _idOf(replica, 'scene_elements');
        expect(await replica.read('scene_elements', id, 'quantity'), '2', reason: replica.deviceId);
        expect(
          await replica.read('scene_elements', id, 'notes'),
          'from a',
          reason: replica.deviceId,
        );
      }
    },
  );

  test('the defaults of a creation reach a replica that never typed anything', () async {
    final all = await shared();
    await addElement(all[0]);
    await settle(all);

    for (final replica in all) {
      final id = await _idOf(replica, 'scene_elements');
      expect(await replica.read('scene_elements', id, 'scene_id'), 'scene-1');
      expect(await replica.read('scene_elements', id, 'quantity'), '');
      expect(await replica.read('scene_elements', id, 'is_deleted'), 0);
    }
  });

  test('a floor is no write: nothing is told, and a settled project stays quiet', () async {
    final all = await shared();
    await addElement(all[0], quantity: '1');
    await addElement(all[1]);
    await settle(all);
    final sent = await relayChangesetCount(relay);
    await settle(all);

    expect(await relayChangesetCount(relay), sent);
    for (final replica in all) {
      expect(await replica.conflicts(), isEmpty, reason: replica.deviceId);
    }
  });
}

/// Get the id of the only live row of [table] of [replica].
Future<String> _idOf(OcptSyncReplica replica, String table) async =>
    (await replica.database.customSelect('SELECT id FROM $table WHERE is_deleted = 0').getSingle())
        .read<String>('id');
