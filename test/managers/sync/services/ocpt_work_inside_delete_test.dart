// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the scenarios of work done inside something another person deleted.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_work_inside_');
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

  Future<List<OcptSyncReplica>> shared(int count) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertPerson('person-1');
    await a.insertLocation('loc-1');
    await a.insertRow(
      a.database.ocptSetsTable,
      'set-1',
      OcptSetsTableCompanion.insert(id: 'set-1', locationId: 'loc-1', name: 'Kitchen'),
    );
    await a.insertRow(
      a.database.ocptScenesTable,
      'scene-1',
      OcptScenesTableCompanion.insert(
        id: 'scene-1',
        screenplayId: ocptSyncReplicaScreenplayId,
        position: 0,
        heading: 'INT. HOUSE - DAY',
        charStart: 0,
        charEnd: 1,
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

  Future<void> addPosition(OcptSyncReplica replica, String id) => replica.insertRow(
    replica.database.ocptPersonPositionsTable,
    id,
    OcptPersonPositionsTableCompanion.insert(
      id: id,
      personId: 'person-1',
      customLabel: const Value('Grip'),
    ),
  );

  Future<List<OcptSyncConflictRow>> deleteConflicts(OcptSyncReplica replica) =>
      replica.conflictsOf(OcptSyncConflictKind.editVersusDelete);

  test('work created inside a deleted row is one card on it, whichever order they meet', () async {
    for (final deleterFirst in [true, false]) {
      final all = await shared(2);
      if (deleterFirst) {
        await all[0].deleteRow('people', 'person-1');
        await all[0].sync(relay);
        await addPosition(all[1], 'pos-1');
        await all[1].sync(relay);
      } else {
        await addPosition(all[1], 'pos-1');
        await all[1].sync(relay);
        await all[0].deleteRow('people', 'person-1');
        await all[0].sync(relay);
      }
      await settle(all);

      for (final replica in all) {
        final cards = await deleteConflicts(replica);
        expect(cards, hasLength(1), reason: '${replica.deviceId} deleterFirst=$deleterFirst');
        expect(cards.single.targetTableName, 'people');
        expect(cards.single.rowId, 'person-1');
        expect(cards.single.loserDeviceId, 'device-b');
        expect(cards.single.winnerDeviceId, 'device-a');
        expect(ocptDecodeFieldValues(cards.single.loserText)['@work'], 'person_positions/pos-1');
      }
      await expectSameConflicts(all);
      for (final replica in all) {
        await replica.close();
      }
      replicas.clear();
      await tempDir.delete(recursive: true);
      tempDir = await createRelayDirectory('ocpt_work_inside_');
      relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
    }
  });

  test('the card lists the work apart from the edited values', () async {
    final all = await shared(2);
    await all[0].deleteRow('people', 'person-1');
    await addPosition(all[1], 'pos-1');
    await settle(all);

    final card = (await all[0].fieldConflicts()).conflicts.single;

    expect(card.workRows, ['person_positions/pos-1']);
    expect(card.editedValues, isEmpty);
    expect(card.isEditVersusDelete, isTrue);
  });

  test('work two levels down is told on the topmost deleted owner, once', () async {
    final all = await shared(2);
    await all[0].deleteRow('locations', 'loc-1');
    await all[1].insertRow(
      all[1].database.ocptSceneSetsTable,
      'link-1',
      OcptSceneSetsTableCompanion.insert(id: 'link-1', sceneId: 'scene-1', setId: 'set-1'),
    );
    await settle(all);

    for (final replica in all) {
      final cards = await deleteConflicts(replica);
      expect(cards, hasLength(1));
      expect(cards.single.targetTableName, 'locations');
      expect(ocptDecodeFieldValues(cards.single.loserText)['@work'], 'scene_sets/link-1');
    }
  });

  test('restore lifts the deletion and brings the work back', () async {
    final all = await shared(3);
    await all[0].deleteRow('people', 'person-1');
    await addPosition(all[1], 'pos-1');
    await settle(all);
    final card = (await deleteConflicts(all[2])).single;

    final outcome = await all[2].decide(card.id, OcptConflictChoice.restore);
    await settle(all);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    for (final replica in all) {
      expect(await replica.read('people', 'person-1', 'is_deleted'), 0);
      expect(await replica.read('person_positions', 'pos-1', 'is_deleted'), 0);
    }
  });

  test('a deletion that leaves rows nobody touched since raises nothing', () async {
    final all = await shared(2);
    await addPosition(all[0], 'pos-old');
    await settle(all);
    await all[0].deleteRow('people', 'person-1');
    await settle(all);

    expect(await deleteConflicts(all[0]), isEmpty);
    expect(await deleteConflicts(all[1]), isEmpty);
  });

  test('the worker knowing of the deletion raises nothing', () async {
    final all = await shared(2);
    await all[0].deleteRow('people', 'person-1');
    await settle(all);
    await addPosition(all[1], 'pos-late');
    await settle(all);

    expect(await deleteConflicts(all[0]), isEmpty);
    expect(await deleteConflicts(all[1]), isEmpty);
  });

  test('an erased person raises nothing', () async {
    final all = await shared(2);
    await all[0].erasePerson('person-1');
    await addPosition(all[1], 'pos-1');
    await settle(all);

    expect(await deleteConflicts(all[0]), isEmpty);
    expect(await deleteConflicts(all[1]), isEmpty);
  });

  test('a scene cut from the text tells the work added to it, and cannot be restored', () async {
    final all = await shared(2);
    // The scene leaves the text through a save, as it does in the editor.
    await all[0].save('Only an action.\n');
    await all[1].insertRow(
      all[1].database.ocptSceneElementsTable,
      'link-1',
      OcptSceneElementsTableCompanion.insert(
        id: 'link-1',
        sceneId: 'scene-1',
        elementId: 'el-1',
        notes: const Value('the knife is rusty'),
      ),
    );
    await settle(all);

    final card = (await deleteConflicts(all[0])).single;
    expect(card.targetTableName, 'scenes');
    expect(ocptDecodeFieldValues(card.loserText)['@work'], 'scene_elements/link-1');
    expect(
      await all[0].decide(card.id, OcptConflictChoice.restore),
      OcptConflictResolveOutcome.nothingToResolve,
    );
    expect(await all[0].read('scenes', 'scene-1', 'is_deleted'), 1);
    expect(
      await all[0].decide(card.id, OcptConflictChoice.leaveDeleted),
      OcptConflictResolveOutcome.resolved,
    );
    expect(await all[0].read('scene_elements', 'link-1', 'notes'), 'the knife is rusty');
  });
}
