// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_project_pairing.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_session_status.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// A relay transport that opens no socket and notes what the manager asks of it on a return.
class _RecordingRelayStorage extends OcptRelayRemoteStorage {
  /// How many times the events socket was asked to reconnect.
  int reconnectCount = 0;

  /// The presence payloads sent.
  final List<String> sentPresence = [];

  /// How many times the relay was asked which blobs it holds, which every catch-up begins with.
  int listBlobsCount = 0;

  /// Emit nothing, opening no socket.
  @override
  Stream<void> get newWorkStream => const Stream.empty();

  /// Emit nothing, opening no socket.
  @override
  Stream<String> get presenceStream => const Stream.empty();

  /// Class constructor
  _RecordingRelayStorage()
    : super(
        logger: const SilentLogger(),
        relayBaseUri: Uri.https('relay.example.org'),
        projectId: 'project-1',
        token: 'token-1',
      );

  /// Note the payload.
  @override
  void sendPresence(String opaquePayload) => sentPresence.add(opaquePayload);

  /// Count the request instead of opening a socket.
  @override
  void reconnectEventsSocket() => reconnectCount++;

  /// Count the request and say the relay holds nothing.
  @override
  Future<ResultWithStatus<OcptBlobStatus, List<String>>> listBlobs() async {
    listBlobsCount++;

    return const ResultWithStatus(status: OcptBlobStatus.ok, value: <String>[]);
  }
}

/// An app life cycle manager whose states a test pushes through [emit], with no widgets binding
/// underneath it.
class _FakeAppLifeCycleManager extends AppLifeCycleManager {
  /// The controller [lifeCycleStream] comes from.
  final StreamController<AppLifecycleState?> _controller = StreamController.broadcast();

  /// Answer with the stream the test drives.
  @override
  Stream<AppLifecycleState?> get lifeCycleStream => _controller.stream;

  /// Tell the listeners the app is now in [state].
  void emit(AppLifecycleState state) => _controller.add(state);
}

/// A minimal [OcptRemoteStorage]: [OcptSyncManager]'s own tests below only care that a session
/// starts and stops around it, never about what it actually stores.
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

/// An [OcptChangesetService] that never touches a real database or transport — see the sync
/// session's own test file for the fuller version this mirrors; this one only needs to prove
/// [OcptSyncManager] wires a session up and tears it down correctly, so it stays minimal.
class _FakeChangesetService extends OcptChangesetService {
  /// How many times a sync was run.
  int syncOnceCalls = 0;

  /// What each sync answers it applied.
  OcptAppliedChanges applied = OcptAppliedChanges.none;

  /// What each sync does before it answers, as applying changes to the file does.
  Future<void> Function()? onApplying;

  /// Class constructor
  _FakeChangesetService()
    : super(
        logger: const SilentLogger(),
        mergeService: const OcptMergeService(logger: SilentLogger()),
      );

  /// Count the sync and answer that it went well, with no conflict.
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
    await onApplying?.call();

    return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: applied);
  }

  /// Answer that the pull went well, with no conflict.
  @override
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges>> pullAndApply({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required String relayId,
    bool retriesEveryParked = false,
    Future<void> Function()? beforeApply,
  }) async =>
      const ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: OcptAppliedChanges.none);
}

/// Run the tests of [OcptSyncManager].
void main() {
  group('openRelayRemoteStorage', () {
    test('builds a relay transport from the pairing and the given project id', () {
      final manager = OcptSyncManager(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );
      final pairing = OcptProjectPairing(
        relayBaseUri: Uri.https('relay.example.org'),
        token: 'token-1',
      );

      final storage = manager.openRelayRemoteStorage(
        pairing,
        'project-1',
        enrolmentSecret: 'secret-1',
      ) as OcptRelayRemoteStorage;

      expect(storage.relayBaseUri, pairing.relayBaseUri);
      expect(storage.projectId, 'project-1');
      expect(storage.token, pairing.token);
      expect(storage.enrolmentSecret, 'secret-1');

      storage.dispose();
    });
  });

  group('relayIdFor', () {
    test('is stable for the same relay base URL', () {
      final pairing = OcptProjectPairing(relayBaseUri: Uri.https('relay.example.org'), token: 't');

      expect(OcptSyncManager.relayIdFor(pairing), OcptSyncManager.relayIdFor(pairing));
    });

    test('differs between two different relays', () {
      final first = OcptProjectPairing(relayBaseUri: Uri.https('relay-a.example.org'), token: 't');
      final second = OcptProjectPairing(relayBaseUri: Uri.https('relay-b.example.org'), token: 't');

      expect(OcptSyncManager.relayIdFor(first), isNot(OcptSyncManager.relayIdFor(second)));
    });
  });

  group('app life cycle', () {
    late OcptProjectDatabase database;
    late _FakeRemoteStorage storage;
    late _FakeChangesetService changesetService;
    late _FakeAppLifeCycleManager lifeCycle;
    late OcptSyncManager manager;

    setUp(() async {
      database = OcptProjectDatabase.memory();
      storage = _FakeRemoteStorage();
      changesetService = _FakeChangesetService();
      lifeCycle = _FakeAppLifeCycleManager();
      manager = OcptSyncManager(changesetService: changesetService, appLifeCycleManager: lifeCycle);
      await manager.initLifeCycle();
      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );
    });

    tearDown(() async {
      await manager.disposeLifeCycle();
      await storage.dispose();
      await database.close();
    });

    test('coming back after the background syncs at once', () async {
      expect(changesetService.syncOnceCalls, 1);

      lifeCycle
        ..emit(AppLifecycleState.inactive)
        ..emit(AppLifecycleState.hidden)
        ..emit(AppLifecycleState.paused)
        ..emit(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(changesetService.syncOnceCalls, 2);

      // The return has been dealt with: another resume alone is not a return.
      lifeCycle.emit(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(changesetService.syncOnceCalls, 2);
    });

    test('coming back reconnects the relay socket and sends a heartbeat', () async {
      final relay = _RecordingRelayStorage();
      addTearDown(relay.dispose);
      await manager.startSyncSession(
        projectId: 'project-2',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-2',
        storage: relay,
      );
      final heartbeatsBefore = relay.sentPresence.length;

      lifeCycle
        ..emit(AppLifecycleState.paused)
        ..emit(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(relay.reconnectCount, 1);
      expect(relay.sentPresence.length, heartbeatsBefore + 1);
    });

    test('coming back catches the file transfers up once the sync succeeded', () async {
      final relay = _RecordingRelayStorage();
      addTearDown(relay.dispose);
      await manager.startSyncSession(
        projectId: 'project-3',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-3',
        storage: relay,
        projectFilePath: p.join(Directory.systemTemp.path, 'ocpt_return_transfers.ocpt'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final listedBefore = relay.listBlobsCount;

      lifeCycle
        ..emit(AppLifecycleState.paused)
        ..emit(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(relay.listBlobsCount, greaterThan(listedBefore));
    });

    test('a window merely losing focus leaves the sync alone', () async {
      lifeCycle
        ..emit(AppLifecycleState.inactive)
        ..emit(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(changesetService.syncOnceCalls, 1);
    });

    test('a return with no session running does nothing', () async {
      await manager.stopSyncSession();

      lifeCycle
        ..emit(AppLifecycleState.paused)
        ..emit(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(changesetService.syncOnceCalls, 1);
    });
  });

  group('sync session lifecycle', () {
    late OcptProjectDatabase database;
    late _FakeRemoteStorage storage;
    late _FakeChangesetService changesetService;
    late OcptSyncManager manager;

    setUp(() {
      database = OcptProjectDatabase.memory();
      storage = _FakeRemoteStorage();
      changesetService = _FakeChangesetService();
      manager = OcptSyncManager(changesetService: changesetService);
    });

    tearDown(() async {
      await manager.stopSyncSession();
      await storage.dispose();
      await database.close();
    });

    test('startSyncSession runs an initial sync and exposes the running session', () async {
      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );

      expect(changesetService.syncOnceCalls, 1);
      expect(manager.syncSession, isNotNull);
      expect(manager.syncStatus, const OcptSyncStatusInSync());
    });

    test('syncNow forwards to the running session', () async {
      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );

      await manager.syncNow();

      expect(changesetService.syncOnceCalls, 2);
    });

    test('syncNow answers the not-running status when no session is running', () async {
      expect(await manager.syncNow(), OcptSyncSessionStatus.notRunning);
    });

    test('pushLocalEditsNow pushes through the running session at once', () async {
      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );

      await manager.pushLocalEditsNow();

      expect(changesetService.syncOnceCalls, 2);
    });

    test('pushLocalEditsNow does nothing when no session is running', () async {
      await manager.pushLocalEditsNow();

      expect(changesetService.syncOnceCalls, 0);
    });

    test('stopSyncSession clears the running session', () async {
      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );

      await manager.stopSyncSession();

      expect(manager.syncSession, isNull);
      expect(manager.syncStatus, isNull);
    });

    test(
      'syncStatusChanges reaches a subscriber that subscribed before the session started',
      () async {
        // The workspace's own status indicator subscribes when it is built — before the project it
        // then opens has started its session. The per-session stream would be null at that point,
        // so this manager-level one has to carry the session's status once it starts, and a null
        // once it stops, for the indicator to ever appear (and later hide).
        final received = <OcptSyncStatus?>[];
        final subscription = manager.syncStatusChanges.listen(received.add);
        addTearDown(subscription.cancel);

        await manager.startSyncSession(
          projectId: 'project-1',
          database: database,
          deviceId: 'device-1',
          relayId: 'relay-1',
          storage: storage,
        );
        await pumpEventQueue();

        expect(received, contains(const OcptSyncStatusInSync()));

        await manager.stopSyncSession();
        await pumpEventQueue();

        expect(
          received.last,
          isNull,
          reason: 'the session stopping closes the stream out with a null',
        );
      },
    );

    test('appliedChanges carries what the session applied, from its very first run', () async {
      const applied = OcptAppliedChanges(tableNames: {'shots'}, screenplayIds: {'screenplay-1'});
      changesetService.applied = applied;
      final received = <OcptAppliedChanges>[];
      final subscription = manager.appliedChanges.listen(received.add);
      addTearDown(subscription.cancel);

      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );
      await pumpEventQueue();

      expect(received, [applied]);

      await manager.stopSyncSession();
      changesetService.applied = OcptAppliedChanges.none;
    });

    test(
      'a rename the session applied is read into the open project before it is announced',
      () async {
        OcptGlobalManager.instance;
        SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
        final propertiesManager = OcptPropertiesManager();
        await propertiesManager.initLifeCycle();
        final tempDir = await Directory.systemTemp.createTemp('ocpt_sync_manager_name_test_');
        final projectsManager = OcptProjectsManager(
          propertiesManager: propertiesManager,
          appLanguageCode: () => 'en',
        );
        await projectsManager.initLifeCycle();
        addTearDown(() async {
          await projectsManager.disposeLifeCycle();
          await tempDir.delete(recursive: true);
        });
        await projectsManager.createProject(
          name: 'My Movie',
          filePath: p.join(tempDir.path, 'movie.ocpt'),
        );
        final project = projectsManager.currentProject!;
        final named = OcptSyncManager(
          changesetService: changesetService,
          projectsManager: projectsManager,
        );
        addTearDown(named.stopSyncSession);

        // What applying the rename does to the file, then what the modes are told.
        changesetService
          ..onApplying = () async {
            await project.fileDatabase
                .into(project.fileDatabase.ocptProjectNamesTable)
                .insertOnConflictUpdate(
                  OcptProjectNamesTableCompanion.insert(
                    id: OcptProjectNameService.rowId(),
                    name: 'Les Vagues',
                  ),
                );
          }
          ..applied = const OcptAppliedChanges(tableNames: {'project_names'}, screenplayIds: {});
        final nameWhenAnnounced = <String>[];
        final subscription = named.appliedChanges.listen(
          (_) => nameWhenAnnounced.add(projectsManager.currentProject!.name),
        );
        addTearDown(subscription.cancel);

        await named.startSyncSession(
          projectId: 'project-1',
          database: project.fileDatabase,
          deviceId: 'device-1',
          relayId: 'relay-1',
          storage: storage,
        );
        await pumpEventQueue();

        expect(nameWhenAnnounced, ['Les Vagues']);
        expect(projectsManager.currentProject!.name, 'Les Vagues');

        await named.stopSyncSession();
        changesetService
          ..onApplying = null
          ..applied = OcptAppliedChanges.none;
      },
    );

    test(
      'a rename announced locally is read into the open project, in order with the others',
      () async {
        OcptGlobalManager.instance;
        SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
        final propertiesManager = OcptPropertiesManager();
        await propertiesManager.initLifeCycle();
        final tempDir = await Directory.systemTemp.createTemp('ocpt_sync_manager_local_name_');
        final projectsManager = OcptProjectsManager(
          propertiesManager: propertiesManager,
          appLanguageCode: () => 'en',
        );
        await projectsManager.initLifeCycle();
        addTearDown(() async {
          await projectsManager.disposeLifeCycle();
          await tempDir.delete(recursive: true);
        });
        await projectsManager.createProject(
          name: 'My Movie',
          filePath: p.join(tempDir.path, 'movie.ocpt'),
        );
        final project = projectsManager.currentProject!;
        final named = OcptSyncManager(
          changesetService: changesetService,
          projectsManager: projectsManager,
        );
        addTearDown(named.disposeLifeCycle);
        final announced = <String>[];
        final subscription = named.appliedChanges.listen(
          (changes) =>
              announced.add('${changes.tableNames.join()}:${projectsManager.currentProject!.name}'),
        );
        addTearDown(subscription.cancel);

        // A decision taken from the conflict journal wrote the name into the file.
        await project.fileDatabase
            .into(project.fileDatabase.ocptProjectNamesTable)
            .insertOnConflictUpdate(
              OcptProjectNamesTableCompanion.insert(
                id: OcptProjectNameService.rowId(),
                name: 'Les Vagues',
              ),
            );
        named
          ..announceLocalChanges(
            const OcptAppliedChanges(tableNames: {'project_names'}, screenplayIds: {}),
          )
          ..announceLocalChanges(
            const OcptAppliedChanges(tableNames: {'shots'}, screenplayIds: {}),
          );
        await pumpEventQueue();

        expect(announced, ['project_names:Les Vagues', 'shots:Les Vagues']);
        expect(projectsManager.currentProject!.name, 'Les Vagues');
      },
    );

    test('starting a session again replaces the one already running', () async {
      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );
      final firstSession = manager.syncSession;

      await manager.startSyncSession(
        projectId: 'project-1',
        database: database,
        deviceId: 'device-1',
        relayId: 'relay-1',
        storage: storage,
      );

      expect(manager.syncSession, isNot(same(firstSession)));
      expect(firstSession!.isRunning, isFalse);
    });
  });
}
