// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// The number of shooting days one peer deletes at once.
const _deletedDays = 2000;

/// The number of slots, under the first days, that the other replica writes under.
const _workedSlots = 90;

/// Run the scenarios of work done under a live row that hangs from something another person
/// deleted, which both sides climb to.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_work_climb_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<List<OcptSyncReplica>> shared({int days = 3}) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.database.transaction(() async {
      await a.database.batch(
        (batch) => batch.insertAll(a.database.ocptShootingDaysTable, [
          for (var i = 0; i < days; i++)
            OcptShootingDaysTableCompanion.insert(id: 'day-$i', date: DateTime.utc(2026, 5)),
        ]),
      );
      final stamps = await OcptRowStampService.seed(database: a.database, deviceId: a.deviceId);
      for (final row in await a.database.select(a.database.ocptShootingDaysTable).get()) {
        stamps.stampExistingRow(table: a.database.ocptShootingDaysTable, rowId: row.id, row: row);
      }
      await stamps.flush(a.database);
    });
    for (var i = 0; i < (days < _workedSlots ? days : _workedSlots); i++) {
      await a.insertSlot('slot-$i', 'day-$i');
    }
    await a.insertRow(
      a.database.ocptRolesTable,
      'role-1',
      OcptRolesTableCompanion.insert(id: 'role-1', name: 'ANNE', kind: OcptRoleKind.speaking),
    );
    await a.sync(relay);
    final copy = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(copy);
    await copy.sync(relay);

    return [a, copy];
  }

  Future<void> addGuest(OcptSyncReplica replica, String id, String slotId) => replica.insertRow(
    replica.database.ocptShootingSlotGuestsTable,
    id,
    OcptShootingSlotGuestsTableCompanion.insert(id: id, slotId: slotId),
  );

  Future<List<OcptSyncConflictRow>> cards(OcptSyncReplica replica) =>
      replica.conflictsOf(OcptSyncConflictKind.editVersusDelete);

  test('the deleter that receives the work under a live row climbs to the deleted owner', () async {
    final all = await shared();
    await all[0].deleteRow('shooting_days', 'day-0');
    await addGuest(all[1], 'guest-1', 'slot-0');
    await all[1].sync(relay);
    // Only the deleter reads: the worker has not heard of the deletion.
    await all[0].sync(relay);

    final found = await cards(all[0]);
    expect(found, hasLength(1));
    expect(found.single.targetTableName, 'shooting_days');
    expect(found.single.rowId, 'day-0');
    expect(ocptDecodeFieldValues(found.single.loserText)['@work'], 'shooting_slot_guests/guest-1');
  });

  test('later work under the same deletion joins the open card', () async {
    final all = await shared();
    await all[0].deleteRow('shooting_days', 'day-0');
    await addGuest(all[1], 'guest-1', 'slot-0');
    await all[1].sync(relay);
    await all[0].sync(relay);
    await addGuest(all[1], 'guest-2', 'slot-0');
    await all[1].sync(relay);
    await all[0].sync(relay);

    final found = await cards(all[0]);
    expect(found, hasLength(1));
    expect(
      ocptDecodeFieldValues(found.single.loserText)['@work'],
      'shooting_slot_guests/guest-1\nshooting_slot_guests/guest-2',
    );
  });

  test('work under a deletion that was decided opens a new card', () async {
    final all = await shared();
    await all[0].deleteRow('shooting_days', 'day-0');
    await addGuest(all[1], 'guest-1', 'slot-0');
    await all[1].sync(relay);
    await all[0].sync(relay);
    final first = (await cards(all[0])).single;
    await all[0].decide(first.id, OcptConflictChoice.leaveDeleted);
    await addGuest(all[1], 'guest-2', 'slot-0');
    await all[1].sync(relay);
    await all[0].sync(relay);

    final found = await cards(all[0]);
    expect(found, hasLength(2));
    expect(found.map((card) => ocptDecodeFieldValues(card.loserText)['@work']).toSet(), {
      'shooting_slot_guests/guest-1',
      'shooting_slot_guests/guest-2',
    });
  });

  test('a row with two deleted owners is told on each of them', () async {
    final all = await shared();
    await all[0].deleteRow('shooting_slots', 'slot-1');
    await all[0].deleteRow('roles', 'role-1');
    await all[1].insertRow(
      all[1].database.ocptShootingSlotCastTable,
      'cast-1',
      OcptShootingSlotCastTableCompanion.insert(id: 'cast-1', slotId: 'slot-1', roleId: 'role-1'),
    );
    await all[1].sync(relay);
    await all[0].sync(relay);

    final tops = {for (final card in await cards(all[0])) card.targetTableName};
    expect(tops, {'shooting_slots', 'roles'});
  });

  test(
    'a deletion of $_deletedDays rows against $_workedSlots new ones is read in a walk',
    () async {
      final all = await shared(days: _deletedDays);
      await all[0].deleteRowsTogether([
        for (var i = 0; i < _deletedDays; i++) ('shooting_days', 'day-$i'),
      ]);
      for (var i = 0; i < _workedSlots; i++) {
        await addGuest(all[1], 'guest-$i', 'slot-$i');
      }
      await all[0].sync(relay);

      final watch = Stopwatch()..start();
      await all[1].sync(relay);
      watch.stop();
      // ignore: avoid_print, the measure of the pull is the output of this test
      print('pull of the deletion: ${watch.elapsedMilliseconds} ms');

      expect((await cards(all[1])).length, _workedSlots);
      expect(watch.elapsedMilliseconds, lessThan(3000));
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
