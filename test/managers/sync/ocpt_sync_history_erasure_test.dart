// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:ocpt_sync_relay/ocpt_sync_relay.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_history_erasure_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_history_erasure_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart' as shelf;

import 'ocpt_sync_history_erasure_test_doubles.dart';
import 'services/ocpt_field_conflict_test_doubles.dart';

/// The person as a replica holds them once deleted.
const _erased = ('', '', true);

/// Run the tests of what a relay keeps of a deleted person.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptHistoryEnvironment environment;

  setUpAll(() async => environment = await OcptHistoryEnvironment.start());
  setUp(() => environment.open());
  tearDown(() => environment.close());

  /// Serve a relay stopped at the end of the test.
  Future<OcptHistoryRelay> relay([String name = 'one']) async {
    final served = await environment.relay(name);
    addTearDown(served.stop);
    return served;
  }

  /// Close [device] at the end of the test.
  OcptHistoryDevice owned(OcptHistoryDevice device) {
    addTearDown(device.close);
    return device;
  }

  /// Get a project shared on [server] by A, with the person, which B also holds.
  Future<(OcptHistoryDevice, OcptHistoryDevice)> shared(OcptHistoryRelay server) async {
    final a = owned(await environment.firstDevice(server));
    await a.addPerson();
    await a.sync(server);
    final b = owned(await a.copy('b'));
    return (a, b);
  }

  /// Send what [device] wrote to [server], reading nothing from it.
  Future<void> push(OcptHistoryDevice device, OcptHistoryRelay server) async {
    final pushed = await device.replica.changesetService.pushLocalEdits(
      database: device.database,
      storage: server.open(),
      relayId: server.baseUri.toString(),
      deviceId: device.replica.deviceId,
    );
    expect(pushed.status.isSuccess, isTrue);
  }

  test('nothing of a deleted person stays on the relay, whoever syncs late', () async {
    final server = await relay();
    final seed = owned(await environment.firstDevice(server));
    // D holds the project as it was before the person was written.
    final d = owned(await seed.copy('d'));
    await seed.addPerson();
    // A version of the project, which travels in the copies.
    await seed.replica.createVersion('With Ada');
    await seed.sync(server);
    final b = owned(await seed.copy('b'));
    // B edits the person and another row while away.
    await b.replica.setColumns('people', ocptHistoryPersonId, {
      'phone': ocptHistoryPhone,
      'city': 'Lyon',
    });
    await b.replica.insertRow(
      b.database.ocptPeopleTable,
      'grace',
      OcptPeopleTableCompanion.insert(id: 'grace', firstName: const Value('Grace')),
    );
    // A publishes a copy holding the person, as a share does.
    await seed.manager.publishSnapshot(
      storage: server.open(),
      projectFilePath: seed.path,
      projectName: 'Movie',
      appVersion: '0.1.0',
      sequenceUpTo: const OcptSequenceNumber(1),
      deviceId: 'device-a',
    );
    expect(server.found(), ocptHistorySecrets.toSet(), reason: 'the search finds them');

    await seed.deletePerson();
    await seed.sync(server);
    expect(server.found(), isEmpty);
    expect(server.mark, isNotNull);

    await b.sync(server);
    expect(server.found(), isEmpty);

    // C joins from the copy, D reads the whole log.
    final joined = await seed.manager.joinFromRelay(
      storage: server.open(),
      parentDirectoryPath: Directory(p.join(environment.directory.path, 'c')).path,
      pairingService: environment.pairingService,
      relayBaseUri: server.baseUri,
      token: 'token-1',
      projectId: ocptHistoryProjectId,
    );
    expect(joined.status, OcptSyncFlowStatus.ok);
    final c = owned(
      OcptHistoryDevice(environment, ocptReplicaOf('device-c', joined.value!), joined.value!),
    );
    for (final device in [c, d, seed, b, d]) {
      await device.sync(server);
    }

    for (final device in [seed, b, c, d]) {
      final people = await device.people();
      expect(people[ocptHistoryPersonId], _erased, reason: device.replica.deviceId);
      expect(people['grace']!.$1, 'Grace', reason: device.replica.deviceId);
      expect(await device.replica.changesetService.parkedSummary(database: device.database), (
        count: 0,
        dominantReason: null,
      ));
    }
    expect(server.found(), isEmpty);
  });

  test('what a device pushes after the cleaning is blanked by whoever reads it', () async {
    final server = await relay();
    final (a, b) = await shared(server);
    await a.deletePerson();
    await a.sync(server);

    // Written before B heard of the deletion: B pushes first and reads afterwards.
    await b.replica.setColumns('people', ocptHistoryPersonId, {
      'first_name': '${ocptHistoryName}2',
    });
    await push(b, server);
    expect(server.found(), {ocptHistoryName});

    // Nobody pulls until much later.
    await a.sync(server);

    expect(server.found(), isEmpty);
    expect((await a.people())[ocptHistoryPersonId], _erased);
  });

  test('a connection lost while blanking what was just read is made up for', () async {
    final server = await relay();
    final (a, b) = await shared(server);
    await a.deletePerson();
    await a.sync(server);
    await b.replica.setColumns('people', ocptHistoryPersonId, {
      'first_name': '${ocptHistoryName}2',
    });
    await push(b, server);
    final probe = OcptHistoryProbeStorage(server.open())..failing.add('replace');

    await a.sync(server, storage: probe);
    expect(server.found(), {ocptHistoryName});
    expect(server.mark, isNull);

    await a.sync(server);

    expect(server.found(), isEmpty);
    expect(server.mark, isNotNull);
  });

  /// Get a project cleaned on [server], to which B then pushed the person's name again.
  Future<OcptHistoryDevice> cleanedThenPushed(OcptHistoryRelay server) async {
    final (a, b) = await shared(server);
    await a.deletePerson();
    await a.sync(server);
    await b.replica.setColumns('people', ocptHistoryPersonId, {
      'first_name': '${ocptHistoryName}2',
    });
    await push(b, server);
    return a;
  }

  for (final isClosedBetween in [false, true]) {
    test('a change that could neither be blanked nor marked is read again'
        '${isClosedBetween ? ' at the next opening' : ''}', () async {
      final server = await relay();
      final a = await cleanedThenPushed(server);
      final probe = OcptHistoryProbeStorage(server.open())
        ..failing.addAll(['clearMark', 'replace']);

      await a.start(server, storage: probe);
      expect(a.manager.syncStatus, isA<OcptSyncStatusInSync>());
      expect(server.found(), {ocptHistoryName});

      if (isClosedBetween) {
        await a.manager.stopSyncSession();
        await a.sync(server);
      } else {
        probe.failing.clear();
        await a.again();
      }

      expect(server.found(), isEmpty);
    });
  }

  test('a relay refusing to blank does not keep a device from reading on', () async {
    final server = await relay();
    final a = await cleanedThenPushed(server);
    final probe = OcptHistoryProbeStorage(server.open())..refusing.addAll(['clearMark', 'replace']);

    await a.sync(server, storage: probe);
    final cursor = await a.database.select(a.database.ocptSyncRelayCursorsTable).getSingle();

    expect(
      cursor.lastAppliedSequence,
      server.store
          .readSince(ocptHistoryProjectId, OcptSequenceNumber.zero)
          .last
          .sequenceNumber
          .value,
    );
  });

  test('two relays reconciled with each other are both cleaned', () async {
    final prep = await relay('prep');
    final set = await relay('set');
    final (a, b) = await shared(prep);
    await a.deletePerson();
    await b.replica.setColumns('people', ocptHistoryPersonId, {'city': 'Lyon'});

    await set.open().append(
      prep.store.readSince(ocptHistoryProjectId, OcptSequenceNumber.zero).first.envelope,
    );
    final upstream = OcptRelayUpstreamClient(baseUri: prep.baseUri, token: 'token-1');
    addTearDown(upstream.close);
    Future<void> reconcile() => OcptRelayReconciler(
      store: set.store,
      upstream: upstream,
    ).reconcileProject(projectId: ocptHistoryProjectId, enrolmentSecret: 'secret');
    await reconcile();
    expect(set.found(), isNotEmpty);

    await a.sync(prep);
    await a.sync(set);
    await reconcile();
    await b.sync(set);
    await reconcile();
    await a.sync(prep);
    await a.sync(set);

    expect(prep.found(), isEmpty);
    expect(set.found(), isEmpty);
    expect((await a.people())[ocptHistoryPersonId], _erased);
    expect((await b.people())[ocptHistoryPersonId], _erased);
  });

  test('two devices cleaning at once leave the relay clean and marked', () async {
    final server = await relay();
    final (a, b) = await shared(server);
    await a.deletePerson();
    await push(a, server);

    await Future.wait([a.start(server), b.start(server)]);
    await a.again();
    await b.again();

    expect(server.found(), isEmpty);
    expect(server.mark, isNotNull);
  });

  for (final step in ['readMark', 'readAll', 'replace', 'upload', 'fetch', 'writeMark']) {
    test('a failure at $step leaves the session in sync, and the next sync finishes', () async {
      final server = await relay();
      final (a, _) = await shared(server);
      await a.deletePerson();
      final probe = OcptHistoryProbeStorage(server.open())..failing.add(step);

      await a.start(server, storage: probe);
      expect(a.manager.syncStatus, isA<OcptSyncStatusInSync>());
      expect(server.mark, isNull);
      expect(probe.count('readMark'), 1, reason: 'no loop');

      probe.failing.clear();
      await a.again();

      expect(server.mark, isNotNull);
      expect(server.found(), isEmpty);
      final uploads = probe.count('upload');
      await a.again();
      expect(probe.count('upload'), uploads, reason: 'a clean history is left alone');
    });
  }

  test('a copy kept instead of the published one is tried once per session', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.deletePerson();
    await push(a, server);
    // Another copy, claiming more of the log than this device has read.
    await a.manager.publishSnapshot(
      storage: server.open(),
      projectFilePath: a.path,
      projectName: 'Movie',
      appVersion: '0.1.0',
      sequenceUpTo: const OcptSequenceNumber(1000),
      deviceId: 'device-a',
    );
    final held = server.copy!.snapshotId;
    final probe = OcptHistoryProbeStorage(server.open());

    await a.start(server, storage: probe);
    await a.again();

    expect(server.copy!.snapshotId, held);
    expect(server.mark, isNull);
    expect(probe.count('upload'), 1);
  });

  test('a parked changeset makes the cleaning wait', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.deletePerson();
    await a.database
        .into(a.database.ocptSyncParkedChangesetsTable)
        .insert(
          OcptSyncParkedChangesetsTableCompanion.insert(
            relayId: 'elsewhere',
            sequence: 1,
            changesetId: 'parked',
            originDeviceId: 'device-z',
            payload: Uint8List(0),
            reason: OcptParkedChangesetReason.unreadable,
            parkedAt: DateTime.utc(2026),
          ),
        );

    await a.start(server);
    expect(server.mark, isNull);
    expect(server.found(), isNotEmpty);

    await a.database.delete(a.database.ocptSyncParkedChangesetsTable).go();
    await a.again();
    expect(server.mark, isNotNull);
    expect(server.found(), isEmpty);
  });

  test('a copy that drops parked changesets reads them again from the relay', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.deletePerson();
    await a.database.customStatement(
      'UPDATE sync_relay_cursors SET last_applied_sequence = 7 '
      "WHERE relay_id = '${server.baseUri}'",
    );
    await a.database
        .into(a.database.ocptSyncParkedChangesetsTable)
        .insert(
          OcptSyncParkedChangesetsTableCompanion.insert(
            relayId: server.baseUri.toString(),
            sequence: 4,
            changesetId: 'parked',
            originDeviceId: 'device-z',
            payload: Uint8List(0),
            reason: OcptParkedChangesetReason.unreadable,
            parkedAt: DateTime.utc(2026),
          ),
        );

    await a.manager.publishSnapshot(
      storage: server.open(),
      projectFilePath: a.path,
      projectName: 'Movie',
      appVersion: '0.1.0',
      sequenceUpTo: const OcptSequenceNumber(3),
      deviceId: 'device-a',
    );
    final (descriptor, bytes) = server.store.fetchLatestSnapshot(ocptHistoryProjectId)!;
    final applied = await a.manager.snapshotService.applySnapshot(
      bytes: bytes,
      descriptor: descriptor,
      parentDirectoryPath: Directory(p.join(environment.directory.path, 'copy')).path,
    );
    final joined = OcptProjectDatabase(File(applied.value!));
    addTearDown(joined.close);
    final cursors = await joined.select(joined.ocptSyncRelayCursorsTable).get();

    expect(cursors.single.lastAppliedSequence, 3);
  });

  test('a copy published by a device unaware of the deletion is replaced again', () async {
    final server = await relay();
    final (a, b) = await shared(server);
    await a.deletePerson();
    await a.sync(server);
    expect(server.mark, isNotNull);

    // B knows nothing of the deletion; its copy claims enough of the log to be kept.
    await b.manager.publishSnapshot(
      storage: server.open(),
      projectFilePath: b.path,
      projectName: 'Movie',
      appVersion: '0.1.0',
      sequenceUpTo: server.copy!.sequenceUpTo,
      deviceId: b.replica.deviceId,
    );
    expect(server.found(), ocptHistorySecrets.toSet());
    expect(server.mark, isNull);

    await a.sync(server);

    expect(server.found(), isEmpty);
    expect(server.mark, isNotNull);
  });

  test('closing the project does not wait for the cleaning, which then stops', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.deletePerson();
    final probe = OcptHistoryProbeStorage(server.open())..gates['replace'] = Completer<void>();

    final started = a.manager.startSyncSession(
      projectId: ocptHistoryProjectId,
      database: a.database,
      deviceId: a.replica.deviceId,
      relayId: server.baseUri.toString(),
      storage: probe,
      projectFilePath: a.path,
      pushInterval: const Duration(hours: 1),
    );
    await started;
    while (probe.count('replace') == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final settled = a.manager.syncSession!.historyPassSettled;
    await a.manager.stopSyncSession();
    probe.gates['replace']!.complete();
    await settled;

    expect(probe.count('upload'), 0);
    expect(server.mark, isNull);
  });

  /// Record on [device] that [personId] was deleted, as a release before the facts did, although
  /// they are still there.
  Future<void> recordStaleErasure(OcptHistoryDevice device, String personId) => device.database
      .into(device.database.ocptLocalErasuresTable)
      .insert(
        OcptLocalErasuresTableCompanion.insert(personId: personId, erasedAt: DateTime.utc(2026)),
      );

  test('a stale local erasure blanks nobody on the relay', () async {
    final server = await relay();
    final (_, b) = await shared(server);
    await recordStaleErasure(b, ocptHistoryPersonId);
    // What B runs before it brings its erasures up to date: the pull of the scene upgrade.
    await b.database.customStatement('UPDATE sync_relay_cursors SET last_applied_sequence = 0');
    final pulled = await b.replica.changesetService.pullAndApply(
      database: b.database,
      storage: server.open(),
      relayId: server.baseUri.toString(),
    );

    expect(pulled.status.isSuccess, isTrue);
    expect(server.found(), ocptHistorySecrets.toSet());
  });

  test('the cleaning waits while the erasures cannot be brought up to date', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.replica.insertRow(
      a.database.ocptPeopleTable,
      'grace',
      OcptPeopleTableCompanion.insert(id: 'grace', firstName: const Value('Grace')),
    );
    await a.sync(server);
    await a.deletePerson();
    await recordStaleErasure(a, 'grace');
    await a.database.customStatement(
      'CREATE TRIGGER refuse BEFORE DELETE ON local_erasures '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    String log() => [
      for (final entry in server.store.readSince(ocptHistoryProjectId, OcptSequenceNumber.zero))
        latin1.decode(entry.envelope.payload),
    ].join();

    await a.start(server);
    expect(server.mark, isNull);
    expect(log(), contains('Grace'));
    expect(server.found(), isNotEmpty);

    await a.database.customStatement('DROP TRIGGER refuse');
    await a.again();
    expect(server.mark, isNotNull);
    expect(server.found(), isEmpty);
    expect(log(), contains('Grace'));
  });

  for (final (title, held, isCleaned) in [
    (
      'a later rule for the same people is left alone',
      (String mark) => 'v2:${mark.substring(3)}',
      false,
    ),
    ('a later rule for other people is cleaned over', (String mark) => 'v2:0000', true),
    ('a mark that reads as none is cleaned over', (String mark) => 'cleaned', true),
  ]) {
    test(title, () async {
      final server = await relay();
      final (a, _) = await shared(server);
      await a.deletePerson();
      await a.sync(server);
      final ours = server.mark!;
      await server.open().writeHistoryMark(held(ours));
      final probe = OcptHistoryProbeStorage(server.open());

      await a.sync(server, storage: probe);

      expect(probe.count('readAll'), isCleaned ? 1 : 0);
      expect(server.mark, isCleaned ? ours : held(ours));
    });
  }

  test('a copy being sent when the project closes is not sent', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.deletePerson();
    await push(a, server);
    final probe = OcptHistoryProbeStorage(server.open())..gates['clearMark'] = Completer<void>();

    await a.manager.startSyncSession(
      projectId: ocptHistoryProjectId,
      database: a.database,
      deviceId: a.replica.deviceId,
      relayId: server.baseUri.toString(),
      storage: probe,
      projectFilePath: a.path,
      pushInterval: const Duration(hours: 1),
    );
    while (probe.count('clearMark') == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final settled = a.manager.syncSession!.historyPassSettled;
    await a.manager.stopSyncSession();
    probe.gates['clearMark']!.complete();
    await settled;

    expect(probe.count('upload'), 0);
    expect(server.copy, isNull);
    expect(server.mark, isNull);
  });

  test('a relay out of reach is left longer each time before the log is read again', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.deletePerson();
    final probe = OcptHistoryProbeStorage(server.open())..failing.add('readAll');
    const delay = Duration(milliseconds: 600);
    Future<void> wait() => Future<void>.delayed(delay + const Duration(milliseconds: 100));

    await a.start(server, storage: probe, historyRetryDelay: delay);
    await a.again();
    expect(probe.count('readAll'), 1, reason: 'too soon');

    await wait();
    await a.again();
    expect(probe.count('readAll'), 2);

    await wait();
    await a.again();
    expect(probe.count('readAll'), 2, reason: 'the wait has doubled');

    probe.failing.clear();
    await wait();
    await a.again();
    expect(probe.count('readAll'), 3);
    expect(server.found(), isEmpty);
  });

  test('a project that cannot be packaged is tried once per session', () async {
    final server = await relay();
    final (a, _) = await shared(server);
    await a.deletePerson();
    final probe = OcptHistoryProbeStorage(server.open());

    await a.start(
      server,
      storage: probe,
      projectFilePath: p.join(environment.directory.path, 'nowhere.ocpt'),
    );
    await a.again();

    expect(probe.count('readAll'), 1);
    expect(server.mark, isNull);
  });

  /// The first name of a second person, deleted while the first one is being cleaned.
  const bob = 'Bobrovnik';

  /// Get a project shared on [server] with both people written in one changeset, held by A and B.
  Future<(OcptHistoryDevice, OcptHistoryDevice)> sharedWithBoth(OcptHistoryRelay server) async {
    final a = owned(await environment.firstDevice(server));
    await a.addPerson();
    await a.replica.insertRow(
      a.database.ocptPeopleTable,
      'bob',
      OcptPeopleTableCompanion.insert(id: 'bob', firstName: const Value(bob)),
    );
    await a.sync(server);
    final b = owned(await a.copy('b'));
    return (a, b);
  }

  /// Open [device] over a probe whose calls named [gated] wait, and wait until one does.
  Future<OcptHistoryProbeStorage> openGated(
    OcptHistoryDevice device,
    OcptHistoryRelay server,
    String gated,
  ) async {
    final probe = OcptHistoryProbeStorage(server.open())..gates[gated] = Completer<void>();
    await device.open(server, storage: probe);
    while (probe.count(gated) == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return probe;
  }

  /// Let the calls of [probe] named [gated] go, and wait for the cleaning of [device] to end.
  Future<void> release(
    OcptHistoryDevice device,
    OcptHistoryProbeStorage probe,
    String gated,
  ) async {
    probe.gates[gated]!.complete();
    await device.manager.syncSession!.historyPassSettled;
  }

  /// Sync both devices until they have each seen what the other did.
  Future<void> settle(OcptHistoryDevice a, OcptHistoryDevice b, OcptHistoryRelay server) async {
    for (final device in [a, b, a]) {
      await device.sync(server);
    }
    expect(server.found(), isEmpty);
    expect(server.found([bob]), isEmpty);
    expect(server.mark, isNotNull);
  }

  test('a cleaning never writes over what another one blanked meanwhile', () async {
    final server = await relay();
    final (a, b) = await sharedWithBoth(server);
    await a.deletePerson();
    final probeA = await openGated(a, server, 'replace');
    await b.deletePerson('bob');
    final probeB = await openGated(b, server, 'clearMark');

    await release(a, probeA, 'replace');
    await release(b, probeB, 'clearMark');

    expect(server.mark, isNotNull);
    expect(server.found([bob]), isEmpty);
    expect(server.found(), isEmpty);
    await a.manager.stopSyncSession();
    await b.manager.stopSyncSession();
    await settle(a, b, server);
  });

  test('blanking what was just read never writes over another cleaning', () async {
    final server = await relay();
    final (a, b) = await sharedWithBoth(server);
    await a.deletePerson();
    await push(a, server);
    await a.database.customStatement('UPDATE sync_relay_cursors SET last_applied_sequence = 0');
    final probe = OcptHistoryProbeStorage(server.open())..gates['replace'] = Completer<void>();
    final pulled = a.replica.changesetService.pullAndApply(
      database: a.database,
      storage: probe,
      relayId: server.baseUri.toString(),
    );
    while (probe.count('replace') == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await b.deletePerson('bob');
    await b.sync(server);
    expect(server.mark, isNotNull);

    probe.gates['replace']!.complete();
    expect((await pulled).status.isSuccess, isTrue);

    expect(server.found([bob]), isEmpty);
    expect(server.found(), isEmpty);
    await settle(a, b, server);
  });

  test('a copy and a mark of an unaware pass leave nobody, published first', () async {
    final server = await relay();
    final (a, b) = await sharedWithBoth(server);
    await a.deletePerson();
    // A has published a copy still holding Bob, and has yet to write its mark.
    final probeA = await openGated(a, server, 'writeMark');
    await b.deletePerson('bob');
    await b.sync(server);

    await release(a, probeA, 'writeMark');

    expect(server.found([bob]), isEmpty);
    await a.manager.stopSyncSession();
    await settle(a, b, server);
  });

  test('a copy and a mark of an unaware pass leave nobody, published second', () async {
    final server = await relay();
    final (a, b) = await sharedWithBoth(server);
    await a.deletePerson();
    // A has built a copy still holding Bob, and has yet to send it.
    final probeA = await openGated(a, server, 'upload');
    await b.deletePerson('bob');
    final probeB = await openGated(b, server, 'writeMark');

    await release(a, probeA, 'upload');
    await release(b, probeB, 'writeMark');

    expect(server.mark, isNotNull);
    expect(server.found([bob]), isEmpty);
    await a.manager.stopSyncSession();
    await b.manager.stopSyncSession();
    await settle(a, b, server);
  });

  test('a proxy that cannot reach the relay keeps what was to blank for later', () async {
    var isDown = false;
    final server = await environment.relay(
      'proxy',
      wrap: (handler) =>
          (request) => isDown && request.method == 'PUT'
          ? shelf.Response(502, body: '<html>Bad gateway</html>')
          : handler(request),
    );
    addTearDown(server.stop);
    final a = await cleanedThenPushed(server);
    Future<int> cursor() async =>
        (await a.database.select(a.database.ocptSyncRelayCursorsTable).getSingle())
            .lastAppliedSequence;
    final before = await cursor();

    isDown = true;
    await a.sync(server);
    expect(await cursor(), before);
    expect(server.found(), {ocptHistoryName});

    isDown = false;
    await a.sync(server);
    expect(server.found(), isEmpty);
    expect(server.mark, isNotNull);
  });

  for (final isParked in [true, false]) {
    final why = isParked ? 'holding a change parked' : 'held back by an unreachable relay';
    test('a device $why does not scrub at each sync', () async {
      final server = await relay();
      final (a, _) = await shared(server);
      await a.deletePerson();
      if (isParked) {
        await a.database
            .into(a.database.ocptSyncParkedChangesetsTable)
            .insert(
              OcptSyncParkedChangesetsTableCompanion.insert(
                relayId: 'elsewhere',
                sequence: 1,
                changesetId: 'parked',
                originDeviceId: 'device-z',
                payload: Uint8List(0),
                reason: OcptParkedChangesetReason.unreadable,
                parkedAt: DateTime.utc(2026),
              ),
            );
      }
      final probe = OcptHistoryProbeStorage(server.open())..failing.add('readAll');
      await a.start(server, storage: probe, historyRetryDelay: const Duration(hours: 1));
      // Every scrub tries to record the erasure again, which these note.
      await a.database.customStatement('CREATE TABLE scrubs (id INTEGER)');
      await a.database.customStatement(
        'CREATE TRIGGER noted BEFORE INSERT ON local_erasures '
        'BEGIN INSERT INTO scrubs VALUES (1); END',
      );

      await a.again();
      await a.again();

      expect(await a.database.customSelect('SELECT id FROM scrubs').get(), isEmpty);
    });
  }

  for (final isOutdated in [false, true]) {
    final why = isOutdated ? 'was replaced meanwhile' : 'could not be replaced';
    test('a change that $why is read again after a mark written over it', () async {
      final server = await relay();
      final (a, b) = await shared(server);
      await a.deletePerson();
      // A has read the log and published its copy, and has yet to write its mark.
      final probe = await openGated(a, server, 'writeMark');
      await b.replica.setColumns('people', ocptHistoryPersonId, {
        'first_name': '${ocptHistoryName}2',
      });
      await push(b, server);
      final failed = OcptHistoryProbeStorage(server.open());
      (isOutdated ? failed.outdating : failed.failing).add('replace');
      final pulled = await a.replica.changesetService.pullAndApply(
        database: a.database,
        storage: failed,
        relayId: server.baseUri.toString(),
      );
      expect(pulled.status.isSuccess, isTrue);

      await release(a, probe, 'writeMark');
      await a.manager.stopSyncSession();
      await a.sync(server);

      expect(server.found(), isEmpty);
    });
  }

  for (final isMarkOutOfReach in [false, true]) {
    test(
      'a change that cannot be blanked leaves no mark, the others blanked'
      '${isMarkOutOfReach ? ', and is read again when the relay is out of reach' : ''}',
      () async {
        final server = await relay();
        final (a, _) = await shared(server);
        await a.deletePerson();
        await a.sync(server);
        expect(server.mark, isNotNull);
        // With no table of conflicts, blanking what names one raises.
        await a.database.customStatement('ALTER TABLE sync_conflicts RENAME TO gone');
        final entries = <OcptStoredChangeset>[];
        for (final (index, table, row) in [
          (1, 'people', ocptHistoryPersonId),
          (2, 'sync_conflicts', 'bad'),
          (3, 'people', ocptHistoryPersonId),
        ]) {
          final envelope = OcptChangesetEnvelope(
            changesetId: 'late-$index',
            originDeviceId: 'device-z',
            lamport: index,
            createdAt: DateTime.utc(2026),
            payload: Uint8List.fromList(
              utf8.encode(
                jsonEncode({
                  'fieldStamps': [
                    {
                      'tableName': table,
                      'rowId': row,
                      'columnName': 'firstName',
                      'value': ocptHistoryName,
                    },
                  ],
                }),
              ),
            ),
          );
          final sequence = (await server.open().append(envelope)).value!;
          entries.add(OcptStoredChangeset(sequenceNumber: sequence, envelope: envelope));
        }
        final probe = OcptHistoryProbeStorage(server.open());
        if (isMarkOutOfReach) {
          probe.failing.add('clearMark');
        }

        final heldBack = await OcptHistoryErasureOps.blankRead(
          database: a.database,
          storage: probe,
          entries: entries,
          logger: const SilentLogger(),
        );

        expect(probe.count('replace'), 2);
        expect(server.mark, isMarkOutOfReach ? isNotNull : isNull);
        expect(heldBack, isMarkOutOfReach ? entries[1].sequenceNumber : isNull);
      },
    );
  }

  for (final delay in [const Duration(hours: 1), Duration.zero]) {
    test('a cleaning that raises is warned of once, and waits $delay', () async {
      final server = await relay();
      final (a, _) = await shared(server);
      await a.deletePerson();
      final logger = FakeLogger();
      final service = OcptHistoryErasureService(logger: logger, retryDelay: delay);
      final probe = OcptHistoryProbeStorage(server.open())..throwing.add('readAll');

      for (var run = 0; run < 3; run++) {
        await service.clean(
          database: a.database,
          storage: probe,
          changesetService: a.replica.changesetService,
          relayId: server.baseUri.toString(),
          deviceId: a.replica.deviceId,
          publishCopy: (_, _) async => fail('nothing is published'),
          isCancelled: () => false,
        );
      }

      expect(probe.count('readAll'), delay == Duration.zero ? 3 : 1);
      final warning = logger.recordsAtLevel(LogsLevel.warn).single;
      expect(warning.message, contains('StateError'));
      expect(warning.message, isNot(contains(ocptHistoryPhone)));
      expect(warning.error, isNull);
      expect(warning.stackTrace, isNotNull);
    });
  }

  test('a relay of an earlier release is left alone', () async {
    final asked = <String>[];
    final server = await environment.relay(
      'old',
      wrap: (handler) => (request) {
        final path = request.url.path;
        if (path.contains('history-mark') || request.method == 'PUT') {
          asked.add(path);
          return shelf.Response.notFound('Route not found');
        }
        return handler(request);
      },
    );
    addTearDown(server.stop);
    final (a, _) = await shared(server);
    await a.deletePerson();
    final probe = OcptHistoryProbeStorage(server.open());

    await a.start(server, storage: probe);
    await a.again();
    await a.again();

    expect(a.manager.syncStatus, isA<OcptSyncStatusInSync>());
    expect(probe.count('readMark'), 1);
    expect(probe.count('readAll'), 0);
    expect(probe.count('upload'), 0);
  });
}
