// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// A transport that reaches [inner] only while [isOnline], and answers the relay as unreachable
/// the rest of the time, as a phone out of the Wi-Fi does.
class _SwitchableStorage implements OcptRemoteStorage {
  /// The transport reached while online.
  final OcptRemoteStorage inner;

  /// Whether the relay can be reached.
  bool isOnline = true;

  /// Forward the pings of [inner].
  @override
  Stream<void> get newWorkStream => inner.newWorkStream;

  /// Forward the presence frames of [inner].
  @override
  Stream<String> get presenceStream => inner.presenceStream;

  /// Class constructor
  _SwitchableStorage(this.inner);

  /// Append through [inner], or fail while offline.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) async => isOnline
      ? inner.append(envelope)
      : const ResultWithStatus(status: OcptRemoteStorageStatus.unreachable);

  /// Read through [inner], or fail while offline.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) async => isOnline
      ? inner.readSince(cursor)
      : const ResultWithStatus(status: OcptRemoteStorageStatus.unreachable);

  /// Upload through [inner], or fail while offline.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) async => isOnline
      ? inner.uploadSnapshot(descriptor, bytes)
      : const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unreachable);

  /// Fetch through [inner], or fail while offline.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() async => isOnline
      ? inner.fetchLatestSnapshot()
      : const ResultWithStatus(status: OcptRemoteStorageStatus.unreachable);

  /// Forward the blob to the wrapped transport.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) =>
      inner.putBlob(blobId, bytes);

  /// Forward the read to the wrapped transport.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) =>
      inner.getBlob(blobId);

  /// Forward the check to the wrapped transport.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) => inner.hasBlob(blobId);

  /// Forward the listing to the wrapped transport.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() => inner.listBlobs();

  /// Forward the presence payload while online.
  @override
  void sendPresence(String opaquePayload) {
    if (isOnline) {
      inner.sendPresence(opaquePayload);
    }
  }
}

/// Run the scenarios of the gestures of the on-set mode two devices make apart.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_on_set_sync_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  /// Build the on-set service one replica writes through.
  OcptOnSetService serviceOf(OcptSyncReplica replica) =>
      OcptOnSetService(logger: const SilentLogger(), deviceId: () async => replica.deviceId);

  /// Settle every replica of [all] on the relay, round after round.
  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  /// Two replicas of a project holding two shots and a shooting day.
  Future<(OcptSyncReplica, OcptSyncReplica)> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.insertShot('shot-2');
    await a.insertDay('day-1');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return (a, b);
  }

  /// Get the live designation of the day `day-1` on [replica], or null when it has none.
  Future<String?> designationOf(OcptSyncReplica replica) async {
    final active = await serviceOf(replica).loadActiveShots(database: replica.database).valueOrFail;

    return active['day-1']?.shotId;
  }

  /// Get every row of the takes table of [replica], tombstones included.
  Future<List<OcptTakeRow>> takeRowsOf(OcptSyncReplica replica) =>
      replica.database.select(replica.database.ocptTakesTable).get();

  /// Get the live takes of [replica], by number.
  Future<List<OcptTake>> liveTakesOf(OcptSyncReplica replica) =>
      serviceOf(replica).loadTakes(database: replica.database).valueOrFail;

  test('two devices designating two shots for the same day converge on one row', () async {
    final (a, b) = await shared();

    await serviceOf(a)
        .setActiveShot(database: a.database, dayId: 'day-1', shotId: 'shot-1')
        .okOrFail;
    await serviceOf(b)
        .setActiveShot(database: b.database, dayId: 'day-1', shotId: 'shot-2')
        .okOrFail;
    await settle([a, b]);

    final onA = await designationOf(a);
    expect(onA, anyOf('shot-1', 'shot-2'));
    expect(await designationOf(b), onA);
    for (final replica in [a, b]) {
      final rows = await replica.database.select(replica.database.ocptActiveShotsTable).get();
      expect(rows.map((row) => row.id), ['day-1'], reason: replica.deviceId);
      expect(await replica.conflicts(), isEmpty, reason: replica.deviceId);
    }
  });

  test('a designation made after the other one has arrived wins on both devices', () async {
    final (a, b) = await shared();

    await serviceOf(a)
        .setActiveShot(database: a.database, dayId: 'day-1', shotId: 'shot-1')
        .okOrFail;
    await settle([a, b]);
    await serviceOf(b)
        .setActiveShot(database: b.database, dayId: 'day-1', shotId: 'shot-2')
        .okOrFail;
    await settle([a, b]);

    expect(await designationOf(a), 'shot-2');
    expect(await designationOf(b), 'shot-2');

    await serviceOf(a).setActiveShot(database: a.database, dayId: 'day-1', shotId: null).okOrFail;
    await settle([a, b]);

    expect(await designationOf(a), isNull);
    expect(await designationOf(b), isNull);
  });

  test('two devices creating take 4 of one shot offline end with one take 4', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.insertDay('day-1');
    for (var count = 0; count < 3; count++) {
      await serviceOf(a)
          .createTake(database: a.database, shotId: 'shot-1', shootingDayId: 'day-1')
          .valueOrFail;
    }
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    final idOnA = await serviceOf(a)
        .createTake(database: a.database, shotId: 'shot-1', shootingDayId: 'day-1')
        .valueOrFail;
    final idOnB = await serviceOf(b)
        .createTake(database: b.database, shotId: 'shot-1', shootingDayId: 'day-1')
        .valueOrFail;
    expect(idOnA, idOnB);
    await serviceOf(a)
        .setTakeVerdict(database: a.database, takeId: idOnA, verdict: OcptTakeVerdict.good)
        .okOrFail;
    await serviceOf(b)
        .setTakeCircled(database: b.database, takeId: idOnB, isCircled: true)
        .okOrFail;
    await settle([a, b]);

    for (final replica in [a, b]) {
      final rows = await takeRowsOf(replica);
      expect(rows.where((row) => row.takeNumber == 4), hasLength(1), reason: replica.deviceId);
      expect(rows, hasLength(4), reason: replica.deviceId);
      final live = await liveTakesOf(replica);
      expect([for (final take in live) take.takeNumber], [1, 2, 3, 4], reason: replica.deviceId);
      expect(live.last.id, idOnA, reason: replica.deviceId);
      // Each device judged a different column of the take: both marks survive.
      expect(live.last.verdict, OcptTakeVerdict.good, reason: replica.deviceId);
      expect(live.last.isCircled, isTrue, reason: replica.deviceId);
    }
  });

  test('a device writing offline pushes everything once the relay is back', () async {
    final (a, b) = await shared();
    final storage = _SwitchableStorage(relay);
    final session = OcptSyncSession(
      logger: const SilentLogger(),
      projectId: 'project-1',
      database: a.database,
      deviceId: a.deviceId,
      relayId: 'relay-1',
      storage: storage,
      changesetService: a.changesetService,
      pushInterval: const Duration(hours: 1),
    );
    await session.start();
    addTearDown(session.stop);
    expect(session.status, const OcptSyncStatusInSync());

    storage.isOnline = false;
    await serviceOf(a)
        .setActiveShot(database: a.database, dayId: 'day-1', shotId: 'shot-1')
        .okOrFail;
    final takeId = await serviceOf(a)
        .createTake(database: a.database, shotId: 'shot-1', shootingDayId: 'day-1')
        .valueOrFail;
    await serviceOf(a)
        .setTakeVerdict(database: a.database, takeId: takeId, verdict: OcptTakeVerdict.noGood)
        .okOrFail;
    await session.pushLocalEditsNow();

    expect(session.status, isA<OcptSyncStatusOffline>());
    expect((session.status as OcptSyncStatusOffline).pendingEditCount, greaterThan(0));
    await b.sync(relay);
    expect(await designationOf(b), isNull);

    storage.isOnline = true;
    await serviceOf(a)
        .setTakeCircled(database: a.database, takeId: takeId, isCircled: true)
        .okOrFail;
    await session.pushLocalEditsNow();
    expect(session.status, const OcptSyncStatusInSync());
    await b.sync(relay);

    expect(await designationOf(b), 'shot-1');
    final live = await liveTakesOf(b);
    expect(live.single.id, takeId);
    expect(live.single.verdict, OcptTakeVerdict.noGood);
    expect(live.single.isCircled, isTrue);
  });
}
