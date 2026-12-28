// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';

import 'services/ocpt_asset_transfer_test_doubles.dart';

/// A changeset service whose syncs can be held open, to see what the return does meanwhile.
class _HoldableChangesetService extends OcptChangesetService {
  /// The gates the next syncs wait for, one each, in order; a sync finding none answers at once.
  final List<Completer<void>> gates = [];

  /// How many syncs started.
  int started = 0;

  /// Class constructor
  _HoldableChangesetService()
    : super(
        logger: const SilentLogger(),
        mergeService: const OcptMergeService(logger: SilentLogger()),
      );

  /// Wait for the gate, then answer that the sync went well.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges>> syncOnce({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required String relayId,
    required String deviceId,
    bool retriesEveryParked = false,
    Future<void> Function()? beforeApply,
  }) async {
    started++;
    if (gates.isNotEmpty) {
      await gates.removeAt(0).future;
    }

    return const ResultWithStatus(
      status: OcptRemoteStorageStatus.ok,
      value: OcptAppliedChanges.none,
    );
  }
}

/// An app life cycle manager whose states a test pushes through [emit].
class _FakeAppLifeCycleManager extends AppLifeCycleManager {
  /// The controller [lifeCycleStream] comes from.
  final StreamController<AppLifecycleState?> _controller = StreamController.broadcast();

  /// Answer with the stream the test drives.
  @override
  Stream<AppLifecycleState?> get lifeCycleStream => _controller.stream;

  /// Tell the listeners the app is now in [state].
  void emit(AppLifecycleState state) => _controller.add(state);

  /// Go to the background and come back.
  void leaveAndReturn() => this
    ..emit(AppLifecycleState.paused)
    ..emit(AppLifecycleState.resumed);
}

/// A pairing service whose pairing is the row alone, without any secure storage.
class _FakePairingService implements OcptPairingService {
  /// Start nothing.
  @override
  Future<void> initLifeCycle() async {}

  /// Remove the pairing row.
  @override
  Future<void> clearPairing({required OcptProjectDatabase database, required String projectId}) =>
      database.delete(database.ocptSyncPairingsTable).go();

  /// The test asks nothing else of it.
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  /// Release nothing.
  @override
  Future<void> disposeLifeCycle() async {}
}

/// A properties manager of a device that joined no project.
class _FakePropertiesManager implements OcptPropertiesManager {
  /// Answer that there was nothing to record.
  @override
  Future<bool> rememberJoinedScreenplays({
    required String projectId,
    required Iterable<String> screenplayIds,
  }) async => true;

  /// The test asks nothing else of it.
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Run the tests of the file transfers a return to the foreground has to bring back.
void main() {
  late TestDevice device;
  late BlobMemoryStorage storage;
  late _HoldableChangesetService changesets;
  late _FakeAppLifeCycleManager lifeCycle;
  late OcptSyncManager manager;
  late TestPhoto photo;

  /// Start a session over the storage, with the transfers running.
  Future<void> startSession() => manager.startSyncSession(
    projectId: 'project-1',
    database: device.database,
    deviceId: 'device-1',
    relayId: 'relay-1',
    storage: storage,
    projectFilePath: device.projectFilePath,
  );

  /// Tell whether the relay holds the photo.
  bool relayHoldsPhoto() =>
      storage.blobs.containsKey(photo.imageDigest) &&
      storage.blobs.containsKey(photo.thumbnailDigest);

  setUp(() async {
    device = await TestDevice.create();
    storage = BlobMemoryStorage();
    changesets = _HoldableChangesetService();
    lifeCycle = _FakeAppLifeCycleManager();
    photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo);
    manager = OcptSyncManager(
      changesetService: changesets,
      appLifeCycleManager: lifeCycle,
      pairingService: _FakePairingService(),
      propertiesManager: _FakePropertiesManager(),
    );
    await manager.initLifeCycle();
  });

  tearDown(() async {
    await manager.disposeLifeCycle();
    await device.close();
  });

  test('an upload the return cut is sent again once the sync is back', () async {
    storage.cutPuts = 2;
    await startSession();
    await eventually(() => storage.putCounts.length == 2);
    expect(storage.blobs, isEmpty);

    lifeCycle.leaveAndReturn();

    await eventually(relayHoldsPhoto);
  });

  test('the same when a gesture starts its own push while the return syncs', () async {
    storage.cutPuts = 2;
    await startSession();
    await eventually(() => storage.putCounts.length == 2);
    final returnSync = Completer<void>();
    final gesturePush = Completer<void>();
    changesets.gates.addAll([returnSync, gesturePush]);
    final startedBefore = changesets.started;

    // The life cycle stream delivers the return later: its sync starts first, then the gesture
    // pushes while it runs, and the push is still held when the return's sync is let go.
    lifeCycle.leaveAndReturn();
    await eventually(() => changesets.started == startedBefore + 1);
    final gesture = manager.pushLocalEditsNow();
    returnSync.complete();
    await eventually(() => changesets.started == startedBefore + 2);
    gesturePush.complete();
    await gesture;

    await eventually(relayHoldsPhoto);
  });

  test('three returns during a long catch-up send each file once', () async {
    final gate = storage.listGate = Completer<void>();
    await startSession();
    await eventually(() => storage.log.contains('list'));

    lifeCycle
      ..leaveAndReturn()
      ..leaveAndReturn()
      ..leaveAndReturn();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(storage.log.where((line) => line == 'list'), hasLength(1));
    gate.complete();

    await eventually(relayHoldsPhoto);
    await eventually(() => storage.log.where((line) => line == 'list').length >= 2);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(storage.putCounts[photo.imageDigest], 1);
    expect(storage.putCounts[photo.thumbnailDigest], 1);
  });

  test('a burst of files arriving is told at most once a second', () async {
    final photos = [for (var n = 0; n < 50; n++) TestPhoto('b$n', 'board $n')];
    for (final burst in photos) {
      await device.addPhoto(burst, withFiles: false, kind: OcptAssetKind.storyboardPanelImage);
      storage.blobs[burst.imageDigest] = burst.image;
      storage.blobs[burst.thumbnailDigest] = burst.thumbnail;
    }
    final told = <Set<OcptAssetKind>>[];
    final watch = Stopwatch()..start();
    final subscription = manager.assetArrivals.listen(told.add);

    await startSession();
    await eventually(() => photos.every((burst) => device.has(burst.imagePath)));
    await Future<void>.delayed(const Duration(milliseconds: 1200));

    expect(told, isNotEmpty);
    expect(told.length, lessThanOrEqualTo(watch.elapsed.inSeconds + 1));
    expect(told.expand((kinds) => kinds).toSet(), {OcptAssetKind.storyboardPanelImage});
    await subscription.cancel();
  });

  test('unsharing tells the files again once the pairing is gone', () async {
    await device.database
        .into(device.database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(
            projectId: 'project-1',
            relayBaseUrl: 'https://relay.example.org/',
          ),
        );
    await startSession();
    final pairings = <Future<int>>[];
    final subscription = manager.assetTransferChanges.listen(
      (_) => pairings.add(
        device.database
            .select(device.database.ocptSyncPairingsTable)
            .get()
            .then((rows) => rows.length),
      ),
    );
    addTearDown(subscription.cancel);

    await manager.unpairProject(database: device.database, projectId: 'project-1');
    await pumpEventQueue();

    expect(await pairings.last, 0);
  });
}
