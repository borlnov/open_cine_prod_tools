// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Replicas of one shared project, in memory, exchanging changesets through folder transports: the
/// scenes they write, the changesets that cannot apply, and the quiet after convergence.
void main() {
  const base = 'INT. HOUSE - DAY\n\nAction one.\n\nEXT. STREET - NIGHT\n\nAction two.';

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  late List<OcptSyncReplica> replicas;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_scene_sync_scenarios_test_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
    replicas = [];
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    await tempDir.delete(recursive: true);
  });

  /// Create the first replica and its [count] - 1 copies, all at the text [base] and synced.
  Future<List<OcptSyncReplica>> shareProject(int count) async {
    final first = await OcptSyncReplica.first('device-0');
    replicas.add(first);
    await first.save(base);
    await first.sync(relay);

    for (var index = 1; index < count; index++) {
      replicas.add(
        await first.copyTo('device-$index', File('${tempDir.path}/replica_$index.ocpt')),
      );
    }

    return List.of(replicas);
  }

  /// Sync every replica of [of] in turn, [rounds] times.
  Future<void> converge(List<OcptSyncReplica> of, {int rounds = 3}) async {
    for (var round = 0; round < rounds; round++) {
      for (final replica in of) {
        await replica.sync(relay);
      }
    }
  }

  Future<int> appendedCount() async =>
      (await relay.readSince(OcptSequenceNumber.zero)).value!.length;

  test('three replicas adding scenes at different places converge on the same scenes', () async {
    final [a, b, c] = await shareProject(3);

    // Two replicas write in parallel, at the two ends of the text; the third catches up, then
    // writes in the middle.
    await a.save('INT. GARAGE - DAY\n\nAction zero.\n\n$base');
    await b.save('$base\n\nINT. ROOF - DAY\n\nAction three.');
    await converge([a, b], rounds: 2);
    await c.sync(relay);
    await c.save(
      (await c.text()).replaceFirst(
        'Action one.\n\n',
        'Action one.\n\nINT. CELLAR - DAY\n\nAction half.\n\n',
      ),
    );
    await converge([a, b, c], rounds: 2);

    final texts = {await a.text(), await b.text(), await c.text()};
    expect(texts, hasLength(1));
    expect((await a.liveScenes()).map((scene) => scene.$3), [
      'INT. GARAGE - DAY',
      'INT. HOUSE - DAY',
      'INT. CELLAR - DAY',
      'EXT. STREET - NIGHT',
      'INT. ROOF - DAY',
    ]);
    expect(await b.liveScenes(), await a.liveScenes());
    expect(await c.liveScenes(), await a.liveScenes());
  });

  test('the same scene added on both replicas ends as one scene, its shots re-pointed', () async {
    final [a, b] = await shareProject(2);
    const garage = '\n\nINT. GARAGE - DAY\n\nAction three.';

    // The two texts differ elsewhere (A edited a line), so each replica mints a scene id of its
    // own for the garage.
    await a.save('${base.replaceFirst('Action one.', 'Action one, A.')}$garage');
    await b.save('$base$garage');
    final garageOnA = (await a.liveSceneIds())['INT. GARAGE - DAY']!;
    final garageOnB = (await b.liveSceneIds())['INT. GARAGE - DAY']!;
    expect(garageOnA, isNot(garageOnB));
    final shotOnA = await a.shotListService
        .createShot(
          database: a.database,
          screenplayId: ocptSyncReplicaScreenplayId,
          sceneId: garageOnA,
        )
        .valueOrFail;
    final shotOnB = await b.shotListService
        .createShot(
          database: b.database,
          screenplayId: ocptSyncReplicaScreenplayId,
          sceneId: garageOnB,
        )
        .valueOrFail;

    await converge([a, b]);

    final survivor = [garageOnA, garageOnB]..sort();
    for (final replica in [a, b]) {
      expect((await replica.liveSceneIds())['INT. GARAGE - DAY'], survivor.first);
      expect(await replica.liveScenes(), hasLength(3));
      for (final shotId in [shotOnA, shotOnB]) {
        final shot = await (replica.database.select(
          replica.database.ocptShotsTable,
        )..where((table) => table.id.equals(shotId))).getSingle();
        expect(shot.sceneId, survivor.first, reason: '${replica.deviceId} shot $shotId');
      }
    }
  });

  test('a rename then an insertion, saved apart and received at once, give the same ids', () async {
    final [a, b] = await shareProject(2);

    await a.save(base.replaceFirst('EXT. STREET - NIGHT', 'EXT. ALLEY - NIGHT'));
    await a.save(
      'INT. GARAGE - DAY\n\nAction zero.\n\n'
      '${base.replaceFirst('EXT. STREET - NIGHT', 'EXT. ALLEY - NIGHT')}',
    );
    await converge([a, b], rounds: 2);

    expect(await b.text(), await a.text());
    expect(await b.liveScenes(), await a.liveScenes());
    expect((await a.liveScenes()).map((scene) => scene.$3), [
      'INT. GARAGE - DAY',
      'INT. HOUSE - DAY',
      'EXT. ALLEY - NIGHT',
    ]);
  });

  test('a scene removed on one replica while another adds a shot to it blocks nothing', () async {
    final [a, b] = await shareProject(2);
    final street = (await b.liveSceneIds())['EXT. STREET - NIGHT']!;

    await a.save('INT. HOUSE - DAY\n\nAction one.');
    final shot = await b.shotListService
        .createShot(
          database: b.database,
          screenplayId: ocptSyncReplicaScreenplayId,
          sceneId: street,
        )
        .valueOrFail;

    await converge([a, b]);

    for (final replica in [a, b]) {
      expect((await replica.changesetService.parkedSummary(database: replica.database)).count, 0);
      expect(await replica.text(), 'INT. HOUSE - DAY\n\nAction one.');
      expect(
        await (replica.database.select(
          replica.database.ocptShotsTable,
        )..where((table) => table.id.equals(shot))).getSingleOrNull(),
        isNotNull,
      );
    }
  });

  test('a changeset whose parent is missing is parked, then applied when it arrives', () async {
    final [a, b] = await shareProject(2);
    final laterRelay = OcptFolderRemoteStorage(Directory('${tempDir.path}/later')..createSync());

    // The new scene reaches `later` alone; the shot on it reaches `relay` alone.
    await a.save('$base\n\nINT. GARAGE - DAY\n\nAction three.');
    await a.changesetService
        .pushLocalEdits(
          database: a.database,
          storage: laterRelay,
          relayId: 'later',
          deviceId: a.deviceId,
        )
        .okOrFail;
    final stampedSoFar = await (a.database.select(
      a.database.ocptRowFieldVersionsTable,
    )..orderBy([(table) => OrderingTerm.desc(table.version)])).get();
    await a.database
        .into(a.database.ocptSyncRelayCursorsTable)
        .insert(
          OcptSyncRelayCursorsTableCompanion.insert(
            relayId: 'relay-1',
            outboxHighWaterMark: Value(stampedSoFar.first.version),
          ),
          mode: InsertMode.insertOrReplace,
        );
    final garage = (await a.liveSceneIds())['INT. GARAGE - DAY']!;
    await a.shotListService
        .createShot(
          database: a.database,
          screenplayId: ocptSyncReplicaScreenplayId,
          sceneId: garage,
        )
        .okOrFail;
    await a.sync(relay);

    await b.sync(relay);
    expect(await b.liveSceneIds(), isNot(contains('INT. GARAGE - DAY')));
    final parked = await b.changesetService.parkedSummary(database: b.database);
    expect(parked.count, 1);
    expect(parked.dominantReason, OcptParkedChangesetReason.missingDependency);
    expect(await b.database.select(b.database.ocptShotsTable).get(), isEmpty);

    await b.sync(laterRelay, relayId: 'later');

    expect((await b.changesetService.parkedSummary(database: b.database)).count, 0);
    expect((await b.liveSceneIds())['INT. GARAGE - DAY'], garage);
    expect(await b.database.select(b.database.ocptShotsTable).get(), hasLength(1));
  });

  test(
    'an edit of a row this replica does not hold is parked, then applied with its row',
    () async {
      final [a, b] = await shareProject(2);
      final laterRelay = OcptFolderRemoteStorage(Directory('${tempDir.path}/later')..createSync());
      final sceneId = (await a.liveSceneIds())['INT. HOUSE - DAY']!;

      // D creates a shot; its changeset reaches B through another relay only.
      final shotId = await a.shotListService
          .createShot(
            database: a.database,
            screenplayId: ocptSyncReplicaScreenplayId,
            sceneId: sceneId,
          )
          .valueOrFail;
      await a.changesetService
          .pushLocalEdits(
            database: a.database,
            storage: laterRelay,
            relayId: 'later',
            deviceId: a.deviceId,
          )
          .okOrFail;

      // C edits a column of that shot: nothing else of the row reaches B with it.
      await relay.append(
        OcptChangesetEnvelope(
          changesetId: 'c-edit',
          originDeviceId: 'device-c',
          lamport: 1000000,
          createdAt: DateTime.utc(2026),
          payload: OcptChangeset(
            fieldStamps: [
              OcptFieldStamp(
                tableName: 'shots',
                rowId: shotId,
                columnName: 'notes',
                value: 'Edited by C',
                version: 1000000,
                deviceId: 'device-c',
              ),
            ],
          ).encode(),
        ),
      );

      await b.sync(relay);
      final parked = await b.changesetService.parkedSummary(database: b.database);
      expect(parked.count, 1);
      expect(parked.dominantReason, OcptParkedChangesetReason.missingDependency);

      await b.sync(laterRelay, relayId: 'later');

      expect((await b.changesetService.parkedSummary(database: b.database)).count, 0);
      final shot = await (b.database.select(
        b.database.ocptShotsTable,
      )..where((table) => table.id.equals(shotId))).getSingle();
      expect(shot.notes, 'Edited by C');
    },
  );

  test('a changeset naming an unknown table is parked, and the other devices carry on', () async {
    final [a, b] = await shareProject(2);

    await relay.append(
      OcptChangesetEnvelope(
        changesetId: 'from-the-future',
        originDeviceId: 'device-future',
        lamport: 1,
        createdAt: DateTime.utc(2026),
        payload: const OcptChangeset(
          fieldStamps: [
            OcptFieldStamp(
              tableName: 'holograms',
              rowId: 'h1',
              columnName: 'id',
              value: 'h1',
              version: 1,
              deviceId: 'device-future',
            ),
          ],
        ).encode(),
      ),
    );
    await a.save('$base\n\nINT. GARAGE - DAY\n\nAction three.');
    await a.sync(relay);

    await b.sync(relay);

    expect(await b.text(), await a.text());
    final parked = await b.changesetService.parkedSummary(database: b.database);
    expect(parked.count, 1);
    expect(parked.dominantReason, OcptParkedChangesetReason.newerPeer);

    // And a payload that is no changeset at all parks too, rather than stopping the pull.
    await relay.append(
      OcptChangesetEnvelope(
        changesetId: 'garbage',
        originDeviceId: 'device-garbage',
        lamport: 1,
        createdAt: DateTime.utc(2026),
        payload: Uint8List.fromList([1, 2, 3]),
      ),
    );
    await b.sync(relay);
    expect((await b.changesetService.parkedSummary(database: b.database)).count, 2);
  });

  test('a changeset read again after the cursor was lost keeps its parking', () async {
    final [_, b] = await shareProject(2);
    await relay.append(
      OcptChangesetEnvelope(
        changesetId: 'garbage',
        originDeviceId: 'device-garbage',
        lamport: 1,
        createdAt: DateTime.utc(2026),
        payload: Uint8List.fromList([1, 2, 3]),
      ),
    );
    await b.sync(relay);
    final first = await b.database.select(b.database.ocptSyncParkedChangesetsTable).getSingle();

    await b.database.customStatement('UPDATE sync_relay_cursors SET last_applied_sequence = 0');
    await b.sync(relay);

    final second = await b.database.select(b.database.ocptSyncParkedChangesetsTable).getSingle();
    expect(second.parkedAt, first.parkedAt);
    expect(second.reason, first.reason);
  });

  test('only the changesets waiting for another are retried, until the next session', () async {
    final [_, b] = await shareProject(2);
    await relay.append(
      OcptChangesetEnvelope(
        changesetId: 'garbage',
        originDeviceId: 'device-garbage',
        lamport: 1,
        createdAt: DateTime.utc(2026),
        payload: Uint8List.fromList([1, 2, 3]),
      ),
    );
    await b.sync(relay);
    // What this build could not read, a build that can would: the payload is mended.
    await b.database.customStatement('UPDATE sync_parked_changesets SET payload = ?', [
      const OcptChangeset(fieldStamps: []).encode(),
    ]);

    await b.sync(relay);
    expect((await b.changesetService.parkedSummary(database: b.database)).count, 1);

    final retried = await b.changesetService.pullAndApply(
      database: b.database,
      storage: relay,
      relayId: 'relay-1',
      retriesEveryParked: true,
    );
    expect(retried.status.isSuccess, isTrue);
    expect((await b.changesetService.parkedSummary(database: b.database)).count, 0);
  });

  test('what a device sent after a parked changeset waits behind it, the others do not', () async {
    final [a, b] = await shareProject(2);

    OcptChangesetEnvelope envelope(String id, String device, String? table) =>
        OcptChangesetEnvelope(
          changesetId: id,
          originDeviceId: device,
          lamport: 1,
          createdAt: DateTime.utc(2026),
          payload: OcptChangeset(
            fieldStamps: [
              if (table != null)
                OcptFieldStamp(
                  tableName: table,
                  rowId: id,
                  columnName: 'id',
                  value: id,
                  version: 1,
                  deviceId: device,
                ),
            ],
          ).encode(),
        );

    await relay.append(envelope('first', 'device-future', 'holograms'));
    // Applicable on its own, but sent by the device whose previous changeset is parked.
    await relay.append(envelope('second', 'device-future', null));
    // Another device's changeset is not held back.
    await relay.append(envelope('third', 'device-other', null));

    await b.sync(relay);

    final parked = await b.database.select(b.database.ocptSyncParkedChangesetsTable).get();
    expect(parked.map((row) => row.changesetId), unorderedEquals(['first', 'second']));
    expect(a.deviceId, isNot(b.deviceId));
  });

  test('replicas that indexed the scenes on their own end with the same scenes', () async {
    final a = await OcptSyncReplica.first('device-a');
    final b = await OcptSyncReplica.first('device-b');
    replicas.addAll([a, b]);

    // What a project shared before scenes were synchronised holds: the same text, scene ids each
    // replica minted on its own, a shot on each, none of it stamped.
    var counter = 0;
    for (final replica in [a, b]) {
      await replica.database.customStatement(
        'UPDATE screenplays SET fountain_text = ? WHERE id = ?',
        [base, ocptSyncReplicaScreenplayId],
      );
      final ids = <String>[];
      for (final (position, heading) in ['INT. HOUSE - DAY', 'EXT. STREET - NIGHT'].indexed) {
        final id = '${replica.deviceId}-scene-${counter++}';
        ids.add(id);
        await replica.database
            .into(replica.database.ocptScenesTable)
            .insert(
              OcptScenesTableCompanion.insert(
                id: id,
                screenplayId: ocptSyncReplicaScreenplayId,
                position: position,
                heading: heading,
                charStart: 0,
                charEnd: 1,
              ),
            );
      }
      await replica.shotListService
          .createShot(
            database: replica.database,
            screenplayId: ocptSyncReplicaScreenplayId,
            sceneId: ids.first,
          )
          .okOrFail;
      await replica.changesetService.stampUnstampedScenes(
        database: replica.database,
        deviceId: replica.deviceId,
      );
    }

    await converge([a, b]);

    expect(await a.liveScenes(), hasLength(2));
    expect(await b.liveScenes(), await a.liveScenes());
    final houseId = (await a.liveSceneIds())['INT. HOUSE - DAY']!;
    for (final replica in [a, b]) {
      final shots = await replica.database.select(replica.database.ocptShotsTable).get();
      expect(shots, hasLength(2));
      expect(shots.map((shot) => shot.sceneId), everyElement(houseId));
    }
  });

  test('a character added on one replica reaches the other as a single role', () async {
    final [a, b] = await shareProject(2);

    await a.save('$base\n\nALICE\nHello there.');
    await converge([a, b]);

    for (final replica in [a, b]) {
      final roles = await (replica.database.select(
        replica.database.ocptRolesTable,
      )..where((table) => table.isDeleted.equals(false))).get();
      expect(roles.where((role) => role.name == 'ALICE'), hasLength(1), reason: replica.deviceId);
    }
    expect(
      (await b.database.select(b.database.ocptRolesTable).get()).map((role) => role.id),
      unorderedEquals((await a.database.select(a.database.ocptRolesTable).get()).map((r) => r.id)),
    );
  });

  test('after convergence, a sync of each replica produces no changeset', () async {
    final [a, b, c] = await shareProject(3);

    await a.save('INT. GARAGE - DAY\n\nAction zero.\n\n$base');
    await b.save('$base\n\nINT. ROOF - DAY\n\nAction three.');
    await converge([a, b, c], rounds: 4);

    final before = await appendedCount();
    for (final replica in [a, b, c]) {
      await replica.sync(relay);
    }

    expect(await appendedCount(), before);
  });
}
