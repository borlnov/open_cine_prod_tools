// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_diagnostics_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_merge_failure.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_parked.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_transport_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_session_status.dart';

/// A minimal [OcptRemoteStorage] a test can ping through [pingNewWork] to simulate another
/// replica's own push. `append`/`readSince`/the snapshot ops are never exercised by
/// [OcptSyncSession] itself (only [_FakeChangesetService] would call them, and it doesn't), so they
/// are stubbed to inert values.
class _FakeRemoteStorage implements OcptRemoteStorage {
  /// The controller behind [newWorkStream].
  final StreamController<void> _newWorkController = StreamController<void>.broadcast();

  /// Emit the pings the test adds to the controller.
  @override
  Stream<void> get newWorkStream => _newWorkController.stream;

  /// Emit nothing.
  @override
  Stream<String> get presenceStream => const Stream.empty();

  /// Accept the envelope, answering with sequence zero.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptSequenceNumber>> append(
    OcptChangesetEnvelope envelope,
  ) async =>
      const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: OcptSequenceNumber.zero);

  /// Answer with an empty log.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, List<OcptStoredChangeset>>> readSince(
    OcptSequenceNumber cursor,
  ) async => const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: []);

  /// Accept the snapshot without keeping it.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> uploadSnapshot(
    OcptSnapshotDescriptor descriptor,
    Uint8List bytes,
  ) async => const StatusWithExtraInfo(status: OcptRemoteStorageStatus.ok);

  /// Answer that no snapshot was ever uploaded.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, (OcptSnapshotDescriptor, Uint8List)>>
  fetchLatestSnapshot() async => const ResultWithStatus(status: OcptRemoteStorageStatus.ok);

  /// Simulates the relay announcing another replica's own push.
  void pingNewWork() => _newWorkController.add(null);

  /// Answer that the transport carries no blobs.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) async =>
      const StatusWithExtraInfo(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) async =>
      const ResultWithStatus(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> hasBlob(String blobId) async =>
      const StatusWithExtraInfo(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> deleteBlob(String blobId) async =>
      const StatusWithExtraInfo(status: OcptBlobStatus.unsupported);

  /// Answer that the transport carries no blobs.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() async =>
      const ResultWithStatus(status: OcptBlobStatus.unsupported);

  /// Answer that the transport has no history calls.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> replaceChangeset(
    OcptStoredChangeset changeset, {
    required String replacedDigest,
  }) async => const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unsupported);

  /// Answer that the transport has no history calls.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, String>> readHistoryMark() async =>
      const ResultWithStatus(status: OcptRemoteStorageStatus.unsupported);

  /// Answer that the transport has no history calls.
  @override
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> writeHistoryMark(String? mark) async =>
      const StatusWithExtraInfo(status: OcptRemoteStorageStatus.unsupported);

  /// Drop the payload.
  @override
  void sendPresence(String opaquePayload) {}

  /// Close the controller behind [newWorkStream].
  Future<void> dispose() => _newWorkController.close();
}

/// An [OcptChangesetService] whose `syncOnce`/`pullAndApply`/`countUnpushedEdits` never touch a
/// real database or transport: each call counts itself and pops its own queued outcome (an
/// [OcptAppliedChanges] to return, an [OcptSyncError] the relay refused with, an exception the
/// transport hit,
/// or a [_DatabaseFailure] to throw), defaulting to "succeeded applying nothing" once
/// its queue runs dry. This is what lets this file test [OcptSyncSession]'s own scheduling and
/// status logic without a real merge to drive.
class _FakeChangesetService extends OcptChangesetService {
  /// How many times a sync was run.
  int syncOnceCalls = 0;

  /// How many times a pull was run.
  int pullAndApplyCalls = 0;

  /// How many times the unpushed edits were counted.
  int countUnpushedEditsCalls = 0;

  /// The number of unpushed edits to answer with.
  int unpushedEditCount = 0;

  /// Whether [countUnpushedEdits] throws instead of answering.
  bool isCountFailing = false;

  /// The outcomes the next syncs answer with, one per call. A status answers that status alone.
  final List<Object> syncOnceOutcomes = [];

  /// The outcomes the next pulls answer with, one per call.
  final List<Object> pullAndApplyOutcomes = [];

  /// What a sync does besides counting itself, such as writing into the database.
  Future<void> Function()? onSyncOnce;

  /// Class constructor
  _FakeChangesetService()
    : super(
        logger: const SilentLogger(),
        mergeService: const OcptMergeService(logger: SilentLogger()),
      );

  /// Count the sync and answer with the next outcome.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges>> syncOnce({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required String relayId,
    required String deviceId,
    bool retriesEveryParked = false,
    Future<void> Function()? beforeApply,
  }) async {
    syncOnceCalls++;
    await onSyncOnce?.call();

    return _resolve(syncOnceOutcomes);
  }

  /// Count the pull and answer with the next outcome.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges>> pullAndApply({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required String relayId,
    bool retriesEveryParked = false,
    Future<void> Function()? beforeApply,
  }) async {
    pullAndApplyCalls++;

    return _resolve(pullAndApplyOutcomes);
  }

  /// Count the call, then answer with the canned count or fail when told to.
  @override
  Future<int> countUnpushedEdits({
    required OcptProjectDatabase database,
    required String relayId,
    required String deviceId,
  }) async {
    countUnpushedEditsCalls++;
    if (isCountFailing) {
      throw StateError('database is closed');
    }

    return unpushedEditCount;
  }

  /// Answer with the next of [outcomes], throwing it when it is an error and repeating a success
  /// when none is left.
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges>> _resolve(
    List<Object> outcomes,
  ) async {
    if (outcomes.isEmpty) {
      return const ResultWithStatus(
        status: OcptRemoteStorageStatus.ok,
        value: OcptAppliedChanges.none,
      );
    }

    final outcome = outcomes.removeAt(0);
    if (outcome is OcptAppliedChanges) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: outcome);
    }
    if (outcome is OcptSyncError) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.rejected, extraInfo: outcome);
    }
    if (outcome is _DatabaseFailure) {
      throw outcome.error;
    }
    if (outcome is OcptRemoteStorageStatus) {
      return ResultWithStatus(status: outcome);
    }
    if (outcome is OcptSyncMergeFailure) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.unreachable, extraInfo: outcome);
    }

    return ResultWithStatus(
      status: OcptRemoteStorageStatus.unreachable,
      extraInfo: OcptSyncTransportFailure(error: outcome),
    );
  }
}

/// A queued outcome of [_FakeChangesetService] that makes the call throw [error], the way the
/// project database failing underneath a run does.
class _DatabaseFailure {
  /// The error to throw.
  final Error error;

  /// Class constructor
  const _DatabaseFailure(this.error);
}

/// Waits for [condition] to become true, polling every 5ms, failing the test if [timeout] elapses
/// first — every timer/stream-driven assertion below uses this instead of a fixed delay, so a
/// regression fails fast rather than flaking or hanging.
Future<void> _waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Run the tests of [OcptSyncSession].
void main() {
  const projectId = 'project-1';
  const deviceId = 'device-1';
  const relayId = 'relay-1';

  late OcptProjectDatabase database;
  late _FakeRemoteStorage storage;
  late _FakeChangesetService changesetService;
  late OcptSyncSession session;

  setUp(() {
    database = OcptProjectDatabase.memory();
    storage = _FakeRemoteStorage();
    changesetService = _FakeChangesetService();
    session = OcptSyncSession(
      logger: const SilentLogger(),
      projectId: projectId,
      database: database,
      deviceId: deviceId,
      relayId: relayId,
      storage: storage,
      changesetService: changesetService,
      // Long enough that no test below sees an unwanted extra tick from it.
      pushInterval: const Duration(hours: 1),
    );
  });

  tearDown(() async {
    await session.stop();
    await storage.dispose();
    await database.close();
  });

  group('the scene upgrade of a project shared before scenes were synchronised', () {
    Future<void> insertUnstampedScene() async {
      await database
          .into(database.ocptScreenplaysTable)
          .insert(
            OcptScreenplaysTableCompanion.insert(
              id: 'screenplay-1',
              title: 'Draft',
              updatedAt: DateTime.utc(2026),
            ),
          );
      await database
          .into(database.ocptScenesTable)
          .insert(
            OcptScenesTableCompanion.insert(
              id: 'scene-1',
              screenplayId: 'screenplay-1',
              position: 0,
              heading: 'INT. HOUSE - DAY',
              charStart: 0,
              charEnd: 1,
            ),
          );
    }

    Future<int> sceneStampCount() async =>
        (await database.select(database.ocptRowFieldVersionsTable).get())
            .where((row) => row.targetTableName == 'scenes')
            .length;

    test('pulls, then stamps the scenes, announcing what the pull applied', () async {
      await insertUnstampedScene();
      const applied = OcptAppliedChanges(tableNames: {'scenes'}, screenplayIds: {'screenplay-1'});
      changesetService.pullAndApplyOutcomes.add(applied);
      final announced = <OcptAppliedChanges>[];
      session.appliedChangesStream.listen(announced.add);

      await session.start();
      await Future<void>.delayed(Duration.zero);

      expect(changesetService.pullAndApplyCalls, 1);
      expect(await sceneStampCount(), greaterThan(0));
      expect(announced, [applied]);
    });

    test('stamps nothing when the pull did not succeed, so it runs again next start', () async {
      await insertUnstampedScene();
      changesetService.pullAndApplyOutcomes.add(OcptRemoteStorageStatus.unreachable);

      await session.start();

      expect(changesetService.pullAndApplyCalls, 1);
      expect(await sceneStampCount(), 0);
    });
  });

  test('the status reports the changesets parked, with the reason most of them wait for', () async {
    await database
        .into(database.ocptSyncParkedChangesetsTable)
        .insert(
          OcptSyncParkedChangesetsTableCompanion.insert(
            relayId: relayId,
            sequence: 1,
            changesetId: 'changeset-1',
            originDeviceId: 'device-2',
            payload: Uint8List(0),
            reason: OcptParkedChangesetReason.newerPeer,
            parkedAt: DateTime.utc(2026),
          ),
        );

    await session.start();

    expect(
      session.status,
      const OcptSyncStatusInSync(
        parked: OcptSyncParked(count: 1, dominantReason: OcptParkedChangesetReason.newerPeer),
      ),
    );
  });

  test('start runs an initial syncOnce and settles before returning', () async {
    await session.start();

    expect(changesetService.syncOnceCalls, 1);
    expect(changesetService.pullAndApplyCalls, 0);
    expect(session.status, const OcptSyncStatusInSync());
  });

  test('a newWorkStream ping triggers a pullAndApply, not a full syncOnce', () async {
    await session.start();
    changesetService.syncOnceCalls = 0;

    storage.pingNewWork();

    await _waitUntil(() => changesetService.pullAndApplyCalls == 1);
    expect(changesetService.syncOnceCalls, 0);
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('the periodic timer runs a syncOnce on its own, with no ping and no manual call', () async {
    session = OcptSyncSession(
      logger: const SilentLogger(),
      projectId: projectId,
      database: database,
      deviceId: deviceId,
      relayId: relayId,
      storage: storage,
      changesetService: changesetService,
      pushInterval: const Duration(milliseconds: 20),
    );

    await session.start();
    expect(changesetService.syncOnceCalls, 1);

    await _waitUntil(() => changesetService.syncOnceCalls >= 2);
  }, timeout: const Timeout(Duration(seconds: 5)));

  group('a local write schedules a push', () {
    const delay = Duration(milliseconds: 60);
    const maxWait = Duration(milliseconds: 200);

    /// Build and start a session with short local edit delays.
    Future<void> startSession() async {
      session = OcptSyncSession(
        logger: const SilentLogger(),
        projectId: projectId,
        database: database,
        deviceId: deviceId,
        relayId: relayId,
        storage: storage,
        changesetService: changesetService,
        pushInterval: const Duration(hours: 1),
        localEditPushDelay: delay,
        localEditPushMaxWait: maxWait,
      );
      await session.start();
      expect(changesetService.syncOnceCalls, 1);
    }

    /// Write a stamp the way a local edit does.
    Future<void> writeStamp(String rowId) => database
        .into(database.ocptRowFieldVersionsTable)
        .insert(
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'people',
            rowId: rowId,
            columnName: 'notes',
            version: 1,
            deviceId: deviceId,
          ),
        );

    test('exactly one push goes out after the delay', () async {
      await startSession();

      await writeStamp('p1');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(changesetService.syncOnceCalls, 1);

      await _waitUntil(() => changesetService.syncOnceCalls == 2);
      await Future<void>.delayed(delay * 3);
      expect(changesetService.syncOnceCalls, 2);
    });

    test('a burst is coalesced and capped by the maximum wait', () async {
      await startSession();

      final started = DateTime.now();
      var count = 0;
      while (changesetService.syncOnceCalls == 1 &&
          DateTime.now().difference(started) < const Duration(seconds: 2)) {
        await writeStamp('p${count++}');
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }

      expect(changesetService.syncOnceCalls, 2);
      expect(count, greaterThan(3));
      expect(
        DateTime.now().difference(started),
        lessThan(maxWait + const Duration(milliseconds: 150)),
      );
    });

    test('what the session own run writes schedules no push', () async {
      await startSession();
      changesetService.onSyncOnce = () => writeStamp('from-pull');

      await session.syncNow();
      await Future<void>.delayed(delay * 4);

      expect(changesetService.syncOnceCalls, 2);
    });

    test('a local edit saved during a run is pushed once the run settles', () async {
      await startSession();
      var hasWritten = false;
      changesetService.onSyncOnce = () async {
        if (!hasWritten) {
          hasWritten = true;
          await writeStamp('typed-meanwhile');
        }
      };
      changesetService.unpushedEditCount = 1;

      await session.syncNow();
      expect(changesetService.syncOnceCalls, 2);

      await _waitUntil(() => changesetService.syncOnceCalls == 3);
      await Future<void>.delayed(delay * 3);
      expect(changesetService.syncOnceCalls, 3);
    });

    test('nothing fires once the session stopped', () async {
      await startSession();

      await writeStamp('p1');
      await session.stop();
      await Future<void>.delayed(delay * 4);

      expect(changesetService.syncOnceCalls, 1);
    });
  });

  group('pushLocalEditsNow', () {
    const delay = Duration(milliseconds: 150);
    const maxWait = Duration(milliseconds: 400);

    /// Build and start a session whose delays are long enough to tell an immediate push from them.
    Future<void> startSession() async {
      session = OcptSyncSession(
        logger: const SilentLogger(),
        projectId: projectId,
        database: database,
        deviceId: deviceId,
        relayId: relayId,
        storage: storage,
        changesetService: changesetService,
        pushInterval: const Duration(hours: 1),
        localEditPushDelay: delay,
        localEditPushMaxWait: maxWait,
      );
      await session.start();
      expect(changesetService.syncOnceCalls, 1);
    }

    /// Write a stamp the way a local edit does.
    Future<void> writeStamp(String rowId) => database
        .into(database.ocptRowFieldVersionsTable)
        .insert(
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'people',
            rowId: rowId,
            columnName: 'notes',
            version: 1,
            deviceId: deviceId,
          ),
        );

    test('pushes without waiting for the delay', () async {
      await startSession();

      await writeStamp('p1');
      await session.pushLocalEditsNow();

      expect(changesetService.syncOnceCalls, 2);
    });

    test('cancels the timers, so no second push follows from them', () async {
      await startSession();

      await writeStamp('p1');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await session.pushLocalEditsNow();
      await Future<void>.delayed(maxWait + delay);

      expect(changesetService.syncOnceCalls, 2);
    });

    test('does no harm when nothing is pending', () async {
      await startSession();

      await session.pushLocalEditsNow();
      await Future<void>.delayed(delay * 2);

      expect(changesetService.syncOnceCalls, 2);
      expect(session.status, const OcptSyncStatusInSync());
    });

    test('does nothing once the session stopped, nor before it started', () async {
      await session.pushLocalEditsNow();
      expect(changesetService.syncOnceCalls, 0);

      await startSession();
      await session.stop();
      await session.pushLocalEditsNow();

      expect(changesetService.syncOnceCalls, 1);
    });

    test('starts no run beside one in flight, and pushes again once it settled', () async {
      await startSession();
      final release = Completer<void>();
      var holdsFirst = true;
      var inFlight = 0;
      var mostInFlight = 0;
      changesetService.onSyncOnce = () async {
        inFlight++;
        mostInFlight = inFlight > mostInFlight ? inFlight : mostInFlight;
        if (holdsFirst) {
          holdsFirst = false;
          await release.future;
        }
        inFlight--;
      };

      final first = session.pushLocalEditsNow();
      await _waitUntil(() => changesetService.syncOnceCalls == 2);
      final second = session.pushLocalEditsNow();
      final third = session.pushLocalEditsNow();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(changesetService.syncOnceCalls, 2);

      release.complete();
      await Future.wait([first, second, third]);

      expect(changesetService.syncOnceCalls, 3);
      expect(mostInFlight, 1);
    });

    test('waits for a run started by something else before it pushes', () async {
      await startSession();
      final release = Completer<void>();
      var holdsFirst = true;
      var inFlight = 0;
      var mostInFlight = 0;
      changesetService.onSyncOnce = () async {
        inFlight++;
        mostInFlight = inFlight > mostInFlight ? inFlight : mostInFlight;
        if (holdsFirst) {
          holdsFirst = false;
          await release.future;
        }
        inFlight--;
      };

      final manual = session.syncNow();
      await _waitUntil(() => changesetService.syncOnceCalls == 2);
      final pushed = session.pushLocalEditsNow();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(changesetService.syncOnceCalls, 2);

      release.complete();
      await Future.wait([manual, pushed]);

      expect(changesetService.syncOnceCalls, 3);
      expect(mostInFlight, 1);
    });
  });

  test('syncNow runs a syncOnce on demand', () async {
    await session.start();
    expect(changesetService.syncOnceCalls, 1);

    await session.syncNow();

    expect(changesetService.syncOnceCalls, 2);
  });

  test('status goes inSync -> syncing -> inSync across a successful run', () async {
    final events = <OcptSyncStatus>[];
    final subscription = session.statusStream.listen(events.add);

    expect(session.status, const OcptSyncStatusInSync(), reason: 'a session starts in sync');

    await session.start();
    // The broadcast controller delivers events asynchronously, so wait for both to land rather
    // than asserting the instant start() returns.
    await _waitUntil(() => events.length >= 2);

    expect(events, [const OcptSyncStatusSyncing(), const OcptSyncStatusInSync()]);
    expect(session.status, const OcptSyncStatusInSync());

    await subscription.cancel();
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('an unreachable transport moves the status to offline, with a pending count', () async {
    changesetService.unpushedEditCount = 3;
    changesetService.syncOnceOutcomes.add(Exception('connection refused'));

    await session.start();

    expect(session.status, const OcptSyncStatusOffline(pendingEditCount: 3));
    expect(changesetService.countUnpushedEditsCalls, 1);
  });

  test('a changeset that cannot be merged moves the status to offline too', () async {
    changesetService.unpushedEditCount = 1;
    changesetService.syncOnceOutcomes.add(OcptSyncMergeFailure(error: StateError('unknown table')));

    await session.start();

    expect(session.status, const OcptSyncStatusOffline(pendingEditCount: 1));
  });

  test('the database failing under a run moves the status to offline too', () async {
    changesetService.unpushedEditCount = 2;
    changesetService.syncOnceOutcomes.add(_DatabaseFailure(StateError('database is closed')));

    await session.start();

    expect(session.status, const OcptSyncStatusOffline(pendingEditCount: 2));
  });

  test('an offline status carries no pending count when the count itself fails', () async {
    changesetService.isCountFailing = true;
    changesetService.syncOnceOutcomes.add(Exception('connection refused'));

    await session.start();

    expect(session.status, const OcptSyncStatusOffline());
    expect(changesetService.countUnpushedEditsCalls, 1);
  });

  test('the relay rejecting a request moves the status to error, with its message', () async {
    changesetService.syncOnceOutcomes.add(
      const OcptSyncError(code: OcptSyncErrorCode.badToken, message: 'token mismatch'),
    );

    await session.start();

    expect(session.status, const OcptSyncStatusError('token mismatch'));
  });

  test('a later successful sync recovers from offline back to inSync', () async {
    changesetService.syncOnceOutcomes.add(Exception('connection refused'));
    await session.start();
    expect(session.status, isA<OcptSyncStatusOffline>());

    await session.syncNow();

    expect(session.status, const OcptSyncStatusInSync());
  });

  test('what a run applied is announced, and a run that applied nothing is not', () async {
    const applied = OcptAppliedChanges(tableNames: {'shots'}, screenplayIds: {});
    changesetService.syncOnceOutcomes
      ..add(applied)
      ..add(OcptAppliedChanges.none);
    final announced = <OcptAppliedChanges>[];
    session.appliedChangesStream.listen(announced.add);

    await session.start();
    await session.syncNow();
    await Future<void>.delayed(Duration.zero);

    expect(announced, [applied]);
  });

  test('stopSyncSession cancels the timer and the subscription, with no leak afterwards', () async {
    session = OcptSyncSession(
      logger: const SilentLogger(),
      projectId: projectId,
      database: database,
      deviceId: deviceId,
      relayId: relayId,
      storage: storage,
      changesetService: changesetService,
      pushInterval: const Duration(milliseconds: 20),
    );
    await session.start();
    final callsAtStop = changesetService.syncOnceCalls;

    await session.stop();
    expect(session.isRunning, isFalse);

    // A ping and enough real time for several timer ticks must do nothing once stopped.
    storage.pingNewWork();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(changesetService.syncOnceCalls, callsAtStop);
    expect(changesetService.pullAndApplyCalls, 0);
  }, timeout: const Timeout(Duration(seconds: 5)));

  group('a run that knocks the session offline names its cause', () {
    late OcptDiagnosticsManager diagnostics;
    late FakeLogger fakeLogger;

    setUp(() async {
      OcptGlobalManager.instance;
      diagnostics = OcptDiagnosticsManager();
      final managers = globalGetIt();
      if (managers.isRegistered<OcptDiagnosticsManager>()) {
        await managers.unregister<OcptDiagnosticsManager>();
      }
      managers.registerSingleton<OcptDiagnosticsManager>(diagnostics);

      fakeLogger = FakeLogger();
      session = OcptSyncSession(
        logger: fakeLogger,
        projectId: projectId,
        database: database,
        deviceId: deviceId,
        relayId: relayId,
        storage: storage,
        changesetService: changesetService,
        pushInterval: const Duration(hours: 1),
      );
    });

    tearDown(() async {
      final managers = globalGetIt();
      if (managers.isRegistered<OcptDiagnosticsManager>()) {
        await managers.unregister<OcptDiagnosticsManager>();
      }
      await diagnostics.disposeLifeCycle();
    });

    /// Make the next run fail with [outcome], on the path that pushes then pulls, or on the one
    /// that only pulls, and wait for the session to go offline.
    Future<void> failOn({required bool isPullOnly, required Object outcome}) async {
      if (isPullOnly) {
        await session.start();
        changesetService.pullAndApplyOutcomes.add(outcome);
        storage.pingNewWork();
        await _waitUntil(() => session.status is OcptSyncStatusOffline);
      } else {
        changesetService.syncOnceOutcomes.add(outcome);
        await session.start();
      }
    }

    /// Get the diagnostics lines that say why the session went offline.
    List<String> causes() => [
      for (final entry in diagnostics.entries)
        if (entry.message.startsWith('offline cause')) entry.message,
    ];

    final causesByOutcome = <String, (Object, String, String)>{
      'a transport failure': (
        Exception('connection refused'),
        'Exception: connection refused',
        '_Exception',
      ),
      'a database failure': (
        _DatabaseFailure(StateError('database is closed')),
        'Bad state: database is closed',
        'StateError',
      ),
      'a status with no detail': (
        OcptRemoteStorageStatus.unreachable,
        'OcptRemoteStorageStatus.unreachable',
        'OcptRemoteStorageStatus',
      ),
    };

    test(
      'two failed runs in a row tell the diagnostics once and log the repeat at debug level',
      () async {
        changesetService.syncOnceOutcomes.add(Exception('connection refused'));
        await session.start();
        changesetService.syncOnceOutcomes.add(Exception('connection refused'));
        await session.syncNow();

        expect(session.status, isA<OcptSyncStatusOffline>());
        expect(causes(), ['offline cause: project=$projectId Exception: connection refused']);
        expect(fakeLogger.recordsAtLevel(LogsLevel.warn), isEmpty);
        expect(fakeLogger.recordsAtLevel(LogsLevel.debug), hasLength(1));
      },
      timeout: const Timeout(Duration(seconds: 5)),
    );

    test('a run that failed again after a success tells the diagnostics again', () async {
      changesetService.syncOnceOutcomes.add(Exception('connection refused'));
      await session.start();
      await session.syncNow();
      expect(session.status, isA<OcptSyncStatusInSync>());
      changesetService.syncOnceOutcomes.add(Exception('connection refused'));
      await session.syncNow();

      expect(causes(), hasLength(2));
    }, timeout: const Timeout(Duration(seconds: 5)));

    for (final isPullOnly in [false, true]) {
      final path = isPullOnly ? 'pulling alone' : 'pushing then pulling';

      causesByOutcome.forEach((name, expected) {
        final (outcome, diagnosticText, _) = expected;

        test(
          '$name while $path is told in the diagnostics with its text, and in no warning',
          () async {
            await failOn(isPullOnly: isPullOnly, outcome: outcome);

            expect(session.status, isA<OcptSyncStatusOffline>());
            expect(causes(), ['offline cause: project=$projectId $diagnosticText']);
            // The failure is told once, by the diagnostics entry above: a warning of its own would
            // be listed a second time as an application entry.
            expect(fakeLogger.recordsAtLevel(LogsLevel.warn), isEmpty);
          },
          timeout: const Timeout(Duration(seconds: 5)),
        );
      });
    }
  });

  test('starting a session twice without stopping answers the already-running status', () async {
    expect(await session.start(), OcptSyncSessionStatus.ok);

    expect(await session.start(), OcptSyncSessionStatus.alreadyRunning);
  });
}
