// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_relay_host_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_presence_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_project_pairing.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_host_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';
import '../../../on_set_photo_test_doubles.dart';

/// The method channel `flutter_secure_storage` talks over — mirrors
/// `ocpt_sync_manager_pairing_test.dart`'s own mock, which this file's [OcptPairingService] needs
/// the exact same wiring for.
const _secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// Back the platform secure storage channel with [store], so no real keychain is needed.
void _mockSecureStorage(Map<String, String> store) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    _secureStorageChannel,
    (call) async {
      final arguments = call.arguments as Map<Object?, Object?>?;
      final key = arguments?['key'] as String?;

      switch (call.method) {
        case 'read':
          return store[key];
        case 'write':
          store[key!] = arguments!['value']! as String;
          return null;
        case 'delete':
          store.remove(key);
          return null;
        case 'deleteAll':
          store.clear();
          return null;
        case 'containsKey':
          return store.containsKey(key);
        case 'readAll':
          return Map<String, String>.from(store);
        default:
          return null;
      }
    },
  );
}

/// An in-memory [OcptRemoteStorage] carrying no network at all.
class _FakeRemoteStorage implements OcptRemoteStorage {
  /// Emit nothing.
  @override
  Stream<void> get newWorkStream => const Stream.empty();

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
}

/// An [OcptSyncManager] recording whether/how [startSyncSession] was called, instead of actually
/// running one: the real [OcptSyncSession.start] would touch the fake transport's own
/// `newWorkStream`/timers, which this file's own tests about the lifecycle hook — not the session
/// itself — have no reason to drive. `ocpt_sync_manager_pairing_test.dart` and
/// `ocpt_sync_manager_snapshot_test.dart` already cover the session's real behaviour.
class _RecordingSyncManager extends OcptSyncManager {
  /// Whether a sync session was started.
  bool startSyncSessionCalled = false;

  /// Whether [startSyncSession] throws once it has recorded its call.
  bool isStartFailing = false;

  /// Whether a sync session was stopped.
  bool stopSyncSessionCalled = false;

  /// The id of the project the session was started for.
  String? startedProjectId;

  /// The assets announced, in order.
  final announcedAssetIds = <String>[];

  /// Class constructor
  _RecordingSyncManager({required OcptPairingService pairingService})
    : super(
        pairingService: pairingService,
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );

  /// Open a storage that accepts everything and holds nothing.
  @override
  OcptRemoteStorage openRelayRemoteStorage(
    OcptProjectPairing pairing,
    String projectId, {
    String? enrolmentSecret,
  }) => _FakeRemoteStorage();

  /// Record the start and the project, and fail as an unreachable relay does when told to.
  @override
  Future<void> startSyncSession({
    required String projectId,
    required OcptProjectDatabase database,
    required String deviceId,
    required String relayId,
    required OcptRemoteStorage storage,
    String? projectFilePath,
    Duration pushInterval = ocptDefaultSyncPushInterval,
    Duration presenceHeartbeatInterval = ocptDefaultPresenceHeartbeatInterval,
    Duration presencePeerTimeout = ocptDefaultPresencePeerTimeout,
  }) async {
    startSyncSessionCalled = true;
    startedProjectId = projectId;
    if (isStartFailing) {
      throw StateError('the relay is unreachable');
    }
  }

  /// Record that the session was stopped.
  @override
  Future<void> stopSyncSession() async {
    stopSyncSessionCalled = true;
  }

  /// Record [assetIds] instead of sending their files.
  @override
  Future<void> announceAssetsAdded(List<String> assetIds) async =>
      announcedAssetIds.addAll(assetIds);
}

/// An [OcptRelayHostManager] recording the workspace's own auto-start-on-open and stop-on-close
/// hosting calls, and reporting whichever host state a test sets, without ever binding a real
/// socket: the real `maybeAutoStartHosting`/`stopHosting` are covered by
/// `ocpt_relay_host_manager_test.dart` — this file's tests are about the workspace's own wiring to
/// them, not their behaviour.
class _RecordingHostManager extends OcptRelayHostManager {
  /// The state the double reports.
  OcptRelayHostState stateToReport;

  /// The state [maybeAutoStartHosting] transitions [state] to, modelling a fresh host start coming
  /// up (`stopped` before, `online` after); null leaves [state] unchanged, modelling a project
  /// reopened while its relay was already up (`online` throughout).
  final OcptRelayHostState? stateAfterAutoStart;

  /// Whether the auto start was attempted.
  bool maybeAutoStartCalled = false;

  /// Whether [maybeAutoStartHosting] throws once it has recorded its call.
  bool isAutoStartFailing = false;

  /// Whether hosting was stopped.
  bool stopHostingCalled = false;

  /// Read the state to report.
  @override
  OcptRelayHostState get state => stateToReport;

  /// Class constructor
  _RecordingHostManager({required this.stateToReport, this.stateAfterAutoStart});

  /// Record the attempt, fail when told to, and move to the state to report after an auto start.
  @override
  Future<void> maybeAutoStartHosting({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required String projectName,
    required String appVersion,
    required String deviceId,
  }) async {
    maybeAutoStartCalled = true;
    if (isAutoStartFailing) {
      throw StateError('the relay cannot be bound');
    }
    if (stateAfterAutoStart != null) {
      stateToReport = stateAfterAutoStart!;
    }
  }

  /// Record that hosting was stopped.
  @override
  Future<void> stopHosting() async {
    stopHostingCalled = true;
  }
}

/// Wait until [condition] holds, letting the real event loop run.
Future<void> _until(bool Function() condition) async {
  for (var attempt = 0; attempt < 500 && !condition(); attempt++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

/// Wait until [manager] holds [order] as the order of the modes on a phone, null for none.
Future<void> _untilStored(OcptPropertiesManager manager, List<OcptWorkspaceMode>? order) async {
  for (var attempt = 0; attempt < 500; attempt++) {
    if (listEquals(await manager.phoneModeOrder.loadOrNull(), order)) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('The order of the modes on a phone never became $order');
}

/// Run the tests of [OcptWorkspaceBloc].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late OcptPairingService pairingService;
  late Map<String, String> secureStore;
  late Directory tempDir;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();

    final configManager = OcptConfigManager();
    await configManager.initLifeCycle();

    secureStore = {};
    _mockSecureStorage(secureStore);

    final secretsManager = OcptSecretsManager(
      propertiesGetter: () => propertiesManager,
      confGetter: () => configManager,
    );
    await secretsManager.initLifeCycle();

    pairingService = OcptPairingService(
      logger: const SilentLogger(),
      secretsManager: secretsManager,
    );
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    secureStore.clear();

    tempDir = await Directory.systemTemp.createTemp("ocpt_workspace_bloc_test_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();

    final result = await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    expect(result.status.isSuccess, isTrue);
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Builds a bloc wired to the test properties manager and, unless the test needs no open
  /// project, the test project manager (already holding an open project by [setUp]).
  OcptWorkspaceBloc buildBloc({
    OcptProjectsManager? overrideProjectsManager,
    OcptSyncManager? syncManager,
    OcptRelayHostManager? hostManager,
  }) => OcptWorkspaceBloc(
    propertiesManager: propertiesManager,
    projectsManager: overrideProjectsManager ?? projectsManager,
    syncManager: syncManager,
    hostManager: hostManager,
  );

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<OcptWorkspaceState> waitForState(
    OcptWorkspaceBloc bloc,
    bool Function(OcptWorkspaceState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  test('copies the pictures the opened project still references, and sends them', () async {
    final original = File(p.join(tempDir.path, 'drawing.jpg'))..writeAsBytesSync(testJpegBytes());
    final database = projectsManager.currentProject!.fileDatabase;
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'asset-1',
            kind: OcptAssetKind.storyboardPanelImage,
            path: original.path,
            addedAt: DateTime.utc(2026),
          ),
        );
    final syncManager = _RecordingSyncManager(pairingService: pairingService);
    final changes = <OcptAppliedChanges>[];
    final subscription = syncManager.appliedChanges.listen(changes.add);
    addTearDown(subscription.cancel);

    final bloc = buildBloc(syncManager: syncManager);
    await waitForState(bloc, (state) => !state.isLoading);
    await _until(() => syncManager.announcedAssetIds.isNotEmpty && changes.isNotEmpty);

    final row = await database.select(database.ocptAssetsTable).getSingle();
    expect(ocptIsOwnedAssetPath(row.path), isTrue);
    expect(syncManager.announcedAssetIds, ['asset-1']);
    expect(changes.single.tableNames, {'assets'});
    await bloc.close();
  });

  group('phone mode order', () {
    tearDown(() => propertiesManager.phoneModeOrder.delete());

    test('is the classic one while nothing is stored', () async {
      final bloc = buildBloc();

      final state = await waitForState(bloc, (state) => !state.isLoading);

      expect(state.phoneModeOrder, ocptClassicPhoneModeOrder);
      await bloc.close();
    });

    test('is the stored one, completed, once loaded', () async {
      await propertiesManager.phoneModeOrder.store([OcptWorkspaceMode.budget]);
      final bloc = buildBloc();

      final state = await waitForState(bloc, (state) => !state.isLoading);

      expect(state.phoneModeOrder, ocptPhoneModeOrderOf([OcptWorkspaceMode.budget]));
      await bloc.close();
    });

    test('is stored and shown when changed, and forgotten when set back to null', () async {
      final bloc = buildBloc();
      await waitForState(bloc, (state) => !state.isLoading);
      final chosen = ocptPhoneModeOrderOf([OcptWorkspaceMode.resources]);

      bloc.add(OcptWorkspacePhoneModeOrderChangedEvent(order: chosen));
      await waitForState(
        bloc,
        (state) => state.phoneModeOrder.first == OcptWorkspaceMode.resources,
      );
      await _untilStored(propertiesManager, chosen);

      bloc.add(const OcptWorkspacePhoneModeOrderChangedEvent(order: null));
      final state = await waitForState(
        bloc,
        (state) => state.phoneModeOrder.first == OcptWorkspaceMode.screenplay,
      );
      expect(state.phoneModeOrder, ocptClassicPhoneModeOrder);
      await _untilStored(propertiesManager, null);
      await bloc.close();
    });
  });

  test('always starts on the screenplay mode, freshly loaded', () async {
    final bloc = buildBloc();

    final state = await waitForState(bloc, (state) => !state.isLoading);

    expect(state.mode, OcptWorkspaceMode.screenplay);
    await bloc.close();
  });

  test('a fresh workspace bloc starts on the screenplay mode even after an earlier one switched '
      'away from it — switching project resets the mode, nothing restores it', () async {
    final firstBloc = buildBloc();
    await waitForState(firstBloc, (state) => !state.isLoading);
    firstBloc.add(const OcptWorkspaceModeSelectedEvent(mode: OcptWorkspaceMode.budget));
    await waitForState(firstBloc, (state) => state.mode == OcptWorkspaceMode.budget);
    await firstBloc.close();

    final secondBloc = buildBloc();
    final state = await waitForState(secondBloc, (state) => !state.isLoading);

    expect(state.mode, OcptWorkspaceMode.screenplay);
    await secondBloc.close();
  });

  test('selecting a mode updates the state without persisting it anywhere', () async {
    final bloc = buildBloc();
    await waitForState(bloc, (state) => !state.isLoading);

    bloc.add(const OcptWorkspaceModeSelectedEvent(mode: OcptWorkspaceMode.schedule));
    final state = await waitForState(bloc, (state) => state.mode == OcptWorkspaceMode.schedule);

    expect(state.mode, OcptWorkspaceMode.schedule);
    await bloc.close();
  });

  test('selecting a mode carries the reveal request it was given', () async {
    final bloc = buildBloc();
    await waitForState(bloc, (state) => !state.isLoading);

    bloc.add(
      const OcptWorkspaceModeSelectedEvent(
        mode: OcptWorkspaceMode.resources,
        revealRequest: OcptResourcesRevealRequest(
          tab: OcptResourcesTab.elements,
          recordId: "element-1",
        ),
      ),
    );
    final state = await waitForState(bloc, (state) => state.revealRequest != null);

    expect(state.mode, OcptWorkspaceMode.resources);
    expect(
      state.revealRequest,
      const OcptResourcesRevealRequest(tab: OcptResourcesTab.elements, recordId: "element-1"),
    );
    await bloc.close();
  });

  test('consuming the reveal request clears it without touching the mode', () async {
    final bloc = buildBloc();
    await waitForState(bloc, (state) => !state.isLoading);
    bloc.add(
      const OcptWorkspaceModeSelectedEvent(
        mode: OcptWorkspaceMode.resources,
        revealRequest: OcptResourcesRevealRequest(tab: OcptResourcesTab.roles, recordId: "role-1"),
      ),
    );
    await waitForState(bloc, (state) => state.revealRequest != null);

    bloc.add(const OcptWorkspaceRevealRequestConsumedEvent());
    final state = await waitForState(bloc, (state) => state.revealRequest == null);

    expect(state.mode, OcptWorkspaceMode.resources);
    await bloc.close();
  });

  test('a plain mode switch clears a reveal request an earlier one left behind', () async {
    final bloc = buildBloc();
    await waitForState(bloc, (state) => !state.isLoading);
    bloc.add(
      const OcptWorkspaceModeSelectedEvent(
        mode: OcptWorkspaceMode.resources,
        revealRequest: OcptResourcesRevealRequest(tab: OcptResourcesTab.roles, recordId: "role-1"),
      ),
    );
    await waitForState(bloc, (state) => state.revealRequest != null);

    bloc.add(const OcptWorkspaceModeSelectedEvent(mode: OcptWorkspaceMode.screenplay));
    final state = await waitForState(bloc, (state) => state.mode == OcptWorkspaceMode.screenplay);

    expect(state.revealRequest, isNull);
    await bloc.close();
  });

  test('loads the single episode a project starts with, landing the selection on it', () async {
    final bloc = buildBloc();

    final state = await waitForState(bloc, (state) => !state.isLoading);

    expect(state.episodes, hasLength(1));
    expect(state.selectedEpisodeId, state.episodes.single.id);
    await bloc.close();
  });

  test('loads every episode in their sortKey order, still landing on the first', () async {
    final project = projectsManager.currentProject!;
    final firstEpisodeId = project.primaryScreenplayId;
    final secondEpisodeId = await projectsManager.screenplayService
        .createEpisode(database: project.database, title: "Episode two")
        .maybeValueOrFail;
    expect(secondEpisodeId, isNotNull);

    final bloc = buildBloc();
    final state = await waitForState(bloc, (state) => !state.isLoading);

    expect(state.episodes.map((episode) => episode.id).toList(), [firstEpisodeId, secondEpisodeId]);
    expect(state.selectedEpisodeId, firstEpisodeId);
    await bloc.close();
  });

  test('selecting an episode changes nothing else', () async {
    final project = projectsManager.currentProject!;
    final secondEpisodeId = await projectsManager.screenplayService
        .createEpisode(database: project.database, title: "Episode two")
        .maybeValueOrFail;
    expect(secondEpisodeId, isNotNull);

    final bloc = buildBloc();
    final loaded = await waitForState(bloc, (state) => !state.isLoading);
    expect(loaded.mode, OcptWorkspaceMode.screenplay);

    bloc.add(OcptWorkspaceEpisodeSelectedEvent(episodeId: secondEpisodeId!));
    final state = await waitForState(bloc, (state) => state.selectedEpisodeId == secondEpisodeId);

    expect(state.selectedEpisodeId, secondEpisodeId);
    expect(state.mode, OcptWorkspaceMode.screenplay);
    expect(state.episodes, hasLength(2));
    await bloc.close();
  });

  test('selecting an episode leaves whichever mode was already active untouched', () async {
    final project = projectsManager.currentProject!;
    final secondEpisodeId = await projectsManager.screenplayService
        .createEpisode(database: project.database, title: "Episode two")
        .maybeValueOrFail;
    expect(secondEpisodeId, isNotNull);

    final bloc = buildBloc();
    await waitForState(bloc, (state) => !state.isLoading);

    bloc.add(const OcptWorkspaceModeSelectedEvent(mode: OcptWorkspaceMode.budget));
    await waitForState(bloc, (state) => state.mode == OcptWorkspaceMode.budget);

    bloc.add(OcptWorkspaceEpisodeSelectedEvent(episodeId: secondEpisodeId!));
    final state = await waitForState(bloc, (state) => state.selectedEpisodeId == secondEpisodeId);

    expect(state.selectedEpisodeId, secondEpisodeId);
    expect(state.mode, OcptWorkspaceMode.budget);
    await bloc.close();
  });

  test(
    'a currentProjectStream reload keeps the selection when it still names a live episode',
    () async {
      final project = projectsManager.currentProject!;
      final secondEpisodeId = await projectsManager.screenplayService
          .createEpisode(database: project.database, title: "Episode two")
          .maybeValueOrFail;
      expect(secondEpisodeId, isNotNull);

      final version = await projectsManager
          .createProjectVersion(name: "Both episodes", note: "")
          .maybeValueOrFail;
      expect(version, isNotNull);

      final bloc = buildBloc();
      final loaded = await waitForState(bloc, (state) => !state.isLoading);
      expect(loaded.selectedEpisodeId, project.primaryScreenplayId);

      bloc.add(OcptWorkspaceEpisodeSelectedEvent(episodeId: secondEpisodeId!));
      await waitForState(bloc, (state) => state.selectedEpisodeId == secondEpisodeId);

      final previewResult = await projectsManager.previewVersion(version!.id);
      expect(previewResult.status.isSuccess, isTrue);

      final state = await waitForState(
        bloc,
        (state) => state.episodes.length == 2 && state.selectedEpisodeId == secondEpisodeId,
      );

      expect(state.selectedEpisodeId, secondEpisodeId);
      expect(state.episodes.map((episode) => episode.id).toList(), contains(secondEpisodeId));
      await bloc.close();
    },
  );

  test('a currentProjectStream reload falls back to the first episode when the selection no longer '
      'names one', () async {
    final project = projectsManager.currentProject!;
    final firstEpisodeId = project.primaryScreenplayId;

    final version = await projectsManager
        .createProjectVersion(name: "One episode only", note: "")
        .maybeValueOrFail;
    expect(version, isNotNull);

    final secondEpisodeId = await projectsManager.screenplayService
        .createEpisode(database: project.database, title: "Episode two")
        .maybeValueOrFail;
    expect(secondEpisodeId, isNotNull);

    final bloc = buildBloc();
    await waitForState(bloc, (state) => !state.isLoading);

    bloc.add(OcptWorkspaceEpisodeSelectedEvent(episodeId: secondEpisodeId!));
    await waitForState(bloc, (state) => state.selectedEpisodeId == secondEpisodeId);

    final previewResult = await projectsManager.previewVersion(version!.id);
    expect(previewResult.status.isSuccess, isTrue);

    final state = await waitForState(
      bloc,
      (state) => state.episodes.length == 1 && state.selectedEpisodeId == firstEpisodeId,
    );

    expect(state.selectedEpisodeId, firstEpisodeId);
    expect(state.episodes.map((episode) => episode.id).toList(), [firstEpisodeId]);
    await bloc.close();
  });

  test('a paired project starts its sync session once the workspace opens', () async {
    final project = projectsManager.currentProject!;
    await pairingService.savePairing(
      database: project.fileDatabase,
      projectId: "project-abc",
      relayBaseUri: Uri.parse("https://relay.example.org/"),
      token: "token-1",
    );

    final syncManager = _RecordingSyncManager(pairingService: pairingService);
    final bloc = buildBloc(syncManager: syncManager);

    await waitForState(bloc, (state) => !state.isLoading);
    await pumpEventQueue();

    expect(syncManager.startSyncSessionCalled, isTrue);
    expect(syncManager.startedProjectId, "project-abc");
    await bloc.close();
  });

  test('a sync session that fails to start leaves the workspace loaded', () async {
    final project = projectsManager.currentProject!;
    await pairingService.savePairing(
      database: project.fileDatabase,
      projectId: "project-abc",
      relayBaseUri: Uri.parse("https://relay.example.org/"),
      token: "token-1",
    );

    final syncManager = _RecordingSyncManager(pairingService: pairingService)
      ..isStartFailing = true;
    final bloc = buildBloc(syncManager: syncManager);

    final state = await waitForState(bloc, (state) => !state.isLoading);
    await pumpEventQueue();

    expect(syncManager.startSyncSessionCalled, isTrue);
    expect(state.isLoading, isFalse);
    await bloc.close();
  });

  test('hosting that fails to auto-start leaves the ordinary session start to run', () async {
    final project = projectsManager.currentProject!;
    await pairingService.savePairing(
      database: project.fileDatabase,
      projectId: "project-abc",
      relayBaseUri: Uri.parse("https://relay.example.org/"),
      token: "token-1",
    );

    final syncManager = _RecordingSyncManager(pairingService: pairingService);
    final hostManager = _RecordingHostManager(stateToReport: const OcptRelayHostStopped())
      ..isAutoStartFailing = true;
    final bloc = buildBloc(syncManager: syncManager, hostManager: hostManager);

    await waitForState(bloc, (state) => !state.isLoading);
    await pumpEventQueue();

    expect(hostManager.maybeAutoStartCalled, isTrue);
    expect(syncManager.startSyncSessionCalled, isTrue);
    await bloc.close();
  });

  test('an unpaired project starts no sync session at all', () async {
    final syncManager = _RecordingSyncManager(pairingService: pairingService);
    final bloc = buildBloc(syncManager: syncManager);

    await waitForState(bloc, (state) => !state.isLoading);
    await pumpEventQueue();

    expect(syncManager.startSyncSessionCalled, isFalse);
    await bloc.close();
  });

  test(
    'a project re-hosted on launch comes up hosting and skips the ordinary session start',
    () async {
      final project = projectsManager.currentProject!;
      await pairingService.savePairing(
        database: project.fileDatabase,
        projectId: "project-abc",
        relayBaseUri: Uri.parse("https://relay.example.org/"),
        token: "token-1",
      );

      final syncManager = _RecordingSyncManager(pairingService: pairingService);
      // A fresh host start: stopped on entry, online after its self-seed, which starts the session
      // itself — so the workspace must not start a second one.
      final hostManager = _RecordingHostManager(
        stateToReport: const OcptRelayHostStopped(),
        stateAfterAutoStart: OcptRelayHostOnline(
          lanBaseUri: Uri.parse("http://192.168.1.42:53187"),
          enrolmentSecret: "secret",
        ),
      );
      final bloc = buildBloc(syncManager: syncManager, hostManager: hostManager);

      await waitForState(bloc, (state) => !state.isLoading);
      await pumpEventQueue();

      expect(hostManager.maybeAutoStartCalled, isTrue);
      expect(syncManager.startSyncSessionCalled, isFalse);
      await bloc.close();
    },
  );

  test(
    'reopening an already-hosted project starts a fresh paired session against the local relay',
    () async {
      // The relay stayed up across the trip home while the session was stopped with the closing
      // database. Hosting is already online on entry (no self-seed), so the workspace has to seed a
      // new session against the local relay the project is still paired to.
      final project = projectsManager.currentProject!;
      await pairingService.savePairing(
        database: project.fileDatabase,
        projectId: "project-abc",
        relayBaseUri: Uri.parse("http://192.168.1.42:47600/"),
        token: "token-1",
      );

      final syncManager = _RecordingSyncManager(pairingService: pairingService);
      final hostManager = _RecordingHostManager(
        stateToReport: OcptRelayHostOnline(
          lanBaseUri: Uri.parse("http://192.168.1.42:47600"),
          enrolmentSecret: "secret",
        ),
      );
      final bloc = buildBloc(syncManager: syncManager, hostManager: hostManager);

      await waitForState(bloc, (state) => !state.isLoading);
      await pumpEventQueue();

      expect(syncManager.startSyncSessionCalled, isTrue);
      expect(syncManager.startedProjectId, "project-abc");
      await bloc.close();
    },
  );

  test('a project that does not re-host still starts its ordinary paired session', () async {
    final project = projectsManager.currentProject!;
    await pairingService.savePairing(
      database: project.fileDatabase,
      projectId: "project-abc",
      relayBaseUri: Uri.parse("https://relay.example.org/"),
      token: "token-1",
    );

    final syncManager = _RecordingSyncManager(pairingService: pairingService);
    final hostManager = _RecordingHostManager(stateToReport: const OcptRelayHostStopped());
    final bloc = buildBloc(syncManager: syncManager, hostManager: hostManager);

    await waitForState(bloc, (state) => !state.isLoading);
    await pumpEventQueue();

    expect(hostManager.maybeAutoStartCalled, isTrue);
    expect(syncManager.startSyncSessionCalled, isTrue);
    await bloc.close();
  });

  test(
    'closing the workspace does not stop hosting (a navigation must not rebind the relay)',
    () async {
      final hostManager = _RecordingHostManager(
        stateToReport: OcptRelayHostOnline(
          lanBaseUri: Uri.parse('http://192.168.1.42:47600'),
          enrolmentSecret: 'secret',
        ),
      );
      final bloc = buildBloc(hostManager: hostManager);

      await waitForState(bloc, (state) => !state.isLoading);
      await bloc.close();

      expect(hostManager.stopHostingCalled, isFalse);
    },
  );

  test(
    'closing the workspace stops the sync session even while hosting (its database is closing)',
    () async {
      final project = projectsManager.currentProject!;
      await pairingService.savePairing(
        database: project.fileDatabase,
        projectId: 'project-abc',
        relayBaseUri: Uri.parse('http://192.168.1.42:47600/'),
        token: 'token-1',
      );

      final syncManager = _RecordingSyncManager(pairingService: pairingService);
      final hostManager = _RecordingHostManager(
        stateToReport: OcptRelayHostOnline(
          lanBaseUri: Uri.parse('http://192.168.1.42:47600'),
          enrolmentSecret: 'secret',
        ),
      );
      final bloc = buildBloc(syncManager: syncManager, hostManager: hostManager);

      await waitForState(bloc, (state) => !state.isLoading);
      await pumpEventQueue();
      await bloc.close();

      // The relay keeps running (see the test above), but the session must not: it would only fail
      // against the database the closing project just closed.
      expect(syncManager.stopSyncSessionCalled, isTrue);
      expect(hostManager.stopHostingCalled, isFalse);
    },
  );

  test(
    'going to an object of another episode selects it, switches the mode and hands the request',
    () async {
      final project = projectsManager.currentProject!;
      final secondEpisodeId = await projectsManager.screenplayService
          .createEpisode(database: project.database, title: "Episode two")
          .maybeValueOrFail;
      expect(secondEpisodeId, isNotNull);
      final bloc = buildBloc();
      final loaded = await waitForState(bloc, (state) => !state.isLoading);
      expect(loaded.selectedEpisodeId, isNot(secondEpisodeId));

      const request = OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: 'shots',
          rowId: 'shot-1',
          conflictId: 'c1',
          mode: OcptWorkspaceMode.shotList,
        ),
      );
      bloc.add(
        OcptWorkspaceModeSelectedEvent(
          mode: OcptWorkspaceMode.shotList,
          episodeId: secondEpisodeId,
          revealRequest: request,
        ),
      );
      final switched = await waitForState(
        bloc,
        (state) => state.mode == OcptWorkspaceMode.shotList,
      );

      expect(switched.selectedEpisodeId, secondEpisodeId);
      expect(switched.revealRequest, request);

      // The mode that took the request tells so: it is one-shot, and the episode stays.
      bloc.add(const OcptWorkspaceRevealRequestConsumedEvent());
      final consumed = await waitForState(bloc, (state) => state.revealRequest == null);
      expect(consumed.selectedEpisodeId, secondEpisodeId);
      expect(consumed.mode, OcptWorkspaceMode.shotList);
      await bloc.close();
    },
  );
}
