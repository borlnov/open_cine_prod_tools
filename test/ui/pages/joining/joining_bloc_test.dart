// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_save_location_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_failure.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_step.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_event.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';

/// The method channel `flutter_secure_storage` talks over — mirrors `sharing_bloc_test.dart`'s own
/// mock, which this file's [OcptPairingService] needs the exact same wiring for (never actually
/// exercised: every fake [OcptSyncManager] below stubs `joinFromRelay` before it would touch it).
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

/// A projects manager whose [newProjectsDirectory] resolves to a fixed [directory] instead of
/// asking `path_provider` for the platform's real Downloads folder — `path_provider`'s desktop
/// implementations need the plugin-registrant plumbing a plain `flutter test` run doesn't reliably
/// provide, exactly the kind of pitfall `AGENTS.md`'s own "flutter test runs on the plain Dart VM"
/// note already flags elsewhere. This is what lets `OcptJoiningBloc._resolveParentDirectoryPath`
/// be exercised for real in these tests.
class _TestProjectsManager extends OcptProjectsManager {
  /// The directory [newProjectsDirectory] and [suggestedProjectsDirectory] always resolve to.
  final Directory directory;

  /// Class constructor
  _TestProjectsManager({required this.directory, super.propertiesManager, super.appLanguageCode});

  /// Answer with the directory the test gave.
  @override
  Future<Directory> newProjectsDirectory() async => directory;

  /// Overridden for the very same reason [newProjectsDirectory] is: the real
  /// [OcptProjectsManager.suggestedProjectsDirectory] falls back to
  /// [OcptProjectsManager.getDefaultProjectsDirectory], which asks `path_provider` for the
  /// platform's real documents directory the moment nothing has been remembered yet — exactly what
  /// a plain `flutter test` run cannot answer.
  @override
  Future<String> suggestedProjectsDirectory() async => directory.path;
}

/// An [OcptSyncManager] whose [joinFromRelay] is entirely stubbed: it never touches the filesystem
/// or the network, returning [joinResultPath] (a project already sitting on disk, created directly
/// through [OcptProjectsManager.createProject] rather than through the real snapshot machinery) —
/// exactly the "fake manager whose join returns a fixed path" this bloc's own tests are meant to
/// use, since the real [OcptSyncManager.joinFromRelay]'s file I/O is covered by
/// `ocpt_sync_manager_snapshot_test.dart` and is the one flaky step under the full suite's parallel
/// load.
///
/// [whileJoining] optionally runs (and is awaited) before returning, standing in for however long a
/// real relay round-trip and snapshot unpacking would take — what lets a test observe
/// `OcptJoiningState.isJoining` while a join is still in flight.
class _FakeSyncManager extends OcptSyncManager {
  /// The path [joinFromRelay] always returns.
  final String joinResultPath;

  /// When set, the failure [joinFromRelay] answers instead of [joinResultPath].
  OcptSyncFlowStatus? failWith;

  /// Optionally awaited before [joinFromRelay] returns.
  final Future<void> Function()? whileJoining;

  /// The answers [joinFromRelay] gives in turn, one per call, before it falls back on [failWith]
  /// or on the joined path: `ok` stands for the joined path.
  final List<OcptSyncFlowStatus> answers = [];

  /// How many times [joinFromRelay] was actually called — zero means a submission never got past
  /// this bloc's own validation.
  int joinCallCount = 0;

  /// The parent directory path of the last [joinFromRelay] call, or null if it never was.
  String? lastParentDirectoryPath;

  /// Whether [isSecureStorageAvailable] answers true.
  bool secureStorageAvailable = true;

  /// The project file [joinFromRelay] answers with when it answers that the project is already
  /// here.
  String? existingProjectPath;

  /// The project files [pairExistingProject] was asked to pair.
  final List<String> pairedExistingPaths = [];

  /// Answer with [secureStorageAvailable], whatever the real secrets manager says.
  @override
  bool get isSecureStorageAvailable => secureStorageAvailable;

  /// Class constructor
  _FakeSyncManager({
    required OcptPairingService pairingService,
    required this.joinResultPath,
    this.whileJoining,
  }) : super(
         pairingService: pairingService,
         changesetService: const OcptChangesetService(
           logger: SilentLogger(),
           mergeService: OcptMergeService(logger: SilentLogger()),
         ),
       );

  /// Record the project file paired, and answer that it went well.
  @override
  Future<StatusWithExtraInfo<OcptSyncFlowStatus>> pairExistingProject({
    required String projectFilePath,
    required OcptPairingService pairingService,
    required Uri relayBaseUri,
    required String token,
  }) async {
    pairedExistingPaths.add(projectFilePath);

    return const StatusWithExtraInfo(status: OcptSyncFlowStatus.ok);
  }

  /// Answer that no name is stored, without a properties manager registered.
  @override
  Future<String?> loadDeviceName() async => null;

  /// Count the call, remember the parent directory, wait for the hook, then fail with the canned
  /// failure or answer with the joined path.
  @override
  Future<ResultWithStatus<OcptSyncFlowStatus, String>> joinFromRelay({
    required OcptRemoteStorage storage,
    required String parentDirectoryPath,
    required OcptPairingService pairingService,
    required Uri relayBaseUri,
    required String token,
  }) async {
    joinCallCount++;
    lastParentDirectoryPath = parentDirectoryPath;
    await whileJoining?.call();
    if (answers.isNotEmpty) {
      final answer = answers.removeAt(0);
      if (answer.isSuccess) {
        return ResultWithStatus(status: answer, value: joinResultPath);
      }
      if (answer == OcptSyncFlowStatus.alreadyHere) {
        return ResultWithStatus(status: answer, value: existingProjectPath);
      }

      return ResultWithStatus(status: answer);
    }
    final failure = failWith;
    if (failure != null) {
      return ResultWithStatus(status: failure);
    }

    return ResultWithStatus(status: OcptSyncFlowStatus.ok, value: joinResultPath);
  }
}

/// A [PlatformManager] whose [isMobile] is stubbed, so a test can exercise either of
/// `OcptJoiningBloc._resolveParentDirectoryPath`'s branches without a real platform underneath it —
/// the same double `ocpt_export_manager_documents_and_write_funnel_test.dart`'s own
/// `_StubPlatformManager` already is.
class _StubPlatformManager extends PlatformManager {
  /// Whether this double stands for a mobile platform.
  @override
  final bool isMobile;

  /// Class constructor
  _StubPlatformManager({required this.isMobile});
}

/// A save location service answering [directoryAnswer] without ever showing a native folder
/// picker, and recording that it was asked — a null answer is the user cancelling the dialog.
class _RecordingSaveLocationService extends OcptSaveLocationService {
  /// The path [pickDirectory] hands back, or null to answer as a cancelled dialog.
  final String? directoryAnswer;

  /// How many times a directory was asked for.
  int askCount = 0;

  /// The confirm-button label of the last [pickDirectory] call, or null if it was never called.
  String? lastConfirmButtonText;

  /// The `initialDirectory` of the last [pickDirectory] call, or null if it was never called or
  /// none was passed.
  String? lastInitialDirectory;

  /// Class constructor
  _RecordingSaveLocationService({this.directoryAnswer}) : super(logger: const SilentLogger());

  /// Count the question, remember the confirm button text and the initial directory, and answer
  /// with the canned directory.
  @override
  Future<String?> pickDirectory({
    required String confirmButtonText,
    String? initialDirectory,
  }) async {
    askCount++;
    lastConfirmButtonText = confirmButtonText;
    lastInitialDirectory = initialDirectory;
    return directoryAnswer;
  }
}

/// An export manager used only to tell `OcptJoiningBloc` desktop from mobile
/// ([OcptExportManager.isMobile]) and, on desktop, to answer its folder picker through
/// [saveLocationService] — [isMobile] defaults to true so a test not exercising the desktop
/// dialog keeps taking the very same no-dialog branch it always has
/// (`OcptProjectsManager.newProjectsDirectory`).
class _FakeExportManager extends OcptExportManager {
  /// Class constructor
  _FakeExportManager({bool isMobile = true, super.saveLocationService})
    : super(
        fileSelectorManager: const FileSelectorManager(),
        platformManager: _StubPlatformManager(isMobile: isMobile),
      );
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

/// A router manager whose [push]/[replace] only record the route they were called with — this
/// bloc's own tests don't build a real GoRouter for it to operate on, exactly
/// `home_bloc_test_doubles.dart`'s own `_RecordingRouterManager`.
class _RecordingRouterManager extends OcptRouterManager {
  /// The last route [push] was called with, or null if it never was.
  OcptRoute? pushedRoute;

  /// The last route [replace] was called with, or null if it never was.
  OcptRoute? replacedRoute;

  /// Record the route pushed, and answer with nothing.
  @override
  Future<Y?> push<Y extends Object?>(
    OcptRoute route, {
    Map<String, String> pathParameters = const <String, String>{},
    Map<String, dynamic> queryParameters = const <String, dynamic>{},
    Object? extra,
  }) async {
    pushedRoute = route;
    return null;
  }

  /// Record the route replaced, and answer with nothing.
  @override
  Future<Y?> replace<Y extends Object?>(
    OcptRoute route, {
    Map<String, String> pathParameters = const <String, String>{},
    Map<String, dynamic> queryParameters = const <String, dynamic>{},
    Object? extra,
  }) async {
    replacedRoute = route;
    return null;
  }
}

/// Run the tests of [OcptJoiningBloc].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptPropertiesManager propertiesManager;
  late OcptPairingService pairingService;
  late Map<String, String> secureStore;
  late Directory tempDir;
  late OcptProjectsManager projectsManager;
  late String joinedProjectPath;

  const relayBaseUri = 'https://relay.example.org/';

  setUpAll(() async {
    // OcptGlobalManager, OcptConfigManager, OcptPropertiesManager and OcptProjectsManager all log
    // through appLogger(), which requires a global manager instance to be set; merely accessing it
    // creates the (otherwise unused) singleton, exactly as `sharing_bloc_test.dart` does.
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

    tempDir = await Directory.systemTemp.createTemp("ocpt_joining_bloc_test_");
    projectsManager = _TestProjectsManager(
      directory: tempDir,
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();

    // Stands in for the project a relay would hand back: written directly through the real
    // create path (never through the relay/snapshot machinery, which `_FakeSyncManager` stubs
    // out entirely), then closed so the bloc's own `OcptProjectsManager.openProject` call is the
    // one that actually opens it, exactly as it would the real joined file.
    joinedProjectPath = p.join(tempDir.path, "joined-shared-movie.ocpt");
    await projectsManager.createProject(name: "Shared Movie", filePath: joinedProjectPath);
    await projectsManager.closeCurrentProject().okOrFail;
  });

  tearDown(() async {
    if (projectsManager.currentProject != null) {
      await projectsManager.closeCurrentProject().okOrFail;
    }
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Builds an [OcptJoiningBloc] over [manager], recording every route [routerManager] is pushed
  /// to.
  OcptJoiningBloc buildBloc({
    required _FakeSyncManager manager,
    required _RecordingRouterManager routerManager,
    OcptExportManager? exportManager,
    AppLifeCycleManager? lifeCycleManager,
    List<Duration> retryDelays = const [],
  }) {
    final bloc = OcptJoiningBloc(
      syncManager: manager,
      projectsManager: projectsManager,
      routerManager: routerManager,
      exportManager: exportManager ?? _FakeExportManager(),
      appLifeCycleManager: lifeCycleManager,
      retryDelays: retryDelays,
    );
    addTearDown(bloc.close);
    return bloc;
  }

  /// A well-formed invite link, exactly what "Copy the invite link" on the Partager screen would
  /// hand over and a manual submission pastes back — built through [OcptRelayInvite.toInviteString]
  /// rather than typed out, so it stays valid if the encoding ever changes.
  final validInviteLink = OcptRelayInvite(
    relayBaseUri: Uri.parse(relayBaseUri),
    projectId: "project-abc",
    token: "token-1",
  ).toInviteString();

  test(
    "a valid manual entry emits the join steps in order then succeeds, without navigating",
    () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      );
      final routerManager = _RecordingRouterManager();
      final bloc = buildBloc(manager: manager, routerManager: routerManager);

      final steps = <OcptJoinStep?>[];
      final subscription = bloc.stream.listen((state) => steps.add(state.joinStep));

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();
      await subscription.cancel();

      expect(steps, [
        OcptJoinStep.connecting,
        OcptJoinStep.downloading,
        OcptJoinStep.opening,
        null,
      ]);
      expect(manager.joinCallCount, 1);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.joinSucceeded, isTrue);
      // The bloc never navigates on its own once a join succeeds: only
      // `OcptJoiningOpenRequestedEvent` does, on the user's own explicit "Ouvrir".
      expect(routerManager.pushedRoute, isNull);
      expect(routerManager.replacedRoute, isNull);
      expect(projectsManager.currentProject?.path, joinedProjectPath);
    },
  );

  test("the page's start reports whether the secure storage is available", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

    bloc.add(const OcptJoiningStartedEvent());
    await pumpEventQueue();
    expect(bloc.state.isSecureStorageAvailable, isTrue);

    manager.secureStorageAvailable = false;
    final otherBloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());
    otherBloc.add(const OcptJoiningStartedEvent());
    await pumpEventQueue();
    expect(otherBloc.state.isSecureStorageAvailable, isFalse);
  });

  for (final (failure, reason) in [
    (OcptSyncFlowStatus.emptyRelay, OcptJoinFailure.emptyRelay),
    (OcptSyncFlowStatus.rejected, OcptJoinFailure.rejected),
    (OcptSyncFlowStatus.unreachable, OcptJoinFailure.unreachable),
    (OcptSyncFlowStatus.snapshotFailed, OcptJoinFailure.snapshotUnreadable),
    (OcptSyncFlowStatus.secureStorageUnavailable, OcptJoinFailure.secureStorageUnavailable),
  ]) {
    test("a join the relay answers with ${failure.name} surfaces the join error", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..failWith = failure;
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      expect(manager.joinCallCount, 1);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.joinFailed, isTrue);
      expect(bloc.state.joinFailure, reason);
      expect(bloc.state.joinSucceeded, isFalse);
      expect(projectsManager.currentProject, isNull);
    });
  }

  group("a failed join", () {
    /// Submit [validInviteLink] to [bloc] as a manual entry, and wait for the answer.
    Future<void> submitAndWait(OcptJoiningBloc bloc) async {
      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();
    }

    test("keeps the invite and is joined again on request", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..answers.add(OcptSyncFlowStatus.rejected);
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

      await submitAndWait(bloc);
      expect(bloc.state.joinFailure, OcptJoinFailure.rejected);
      expect(bloc.state.invite?.projectId, "project-abc");

      bloc.add(const OcptJoiningRetryRequestedEvent(destinationConfirmButtonText: "Join here"));
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
      expect(bloc.state.joinFailure, isNull);
      expect(projectsManager.currentProject?.path, joinedProjectPath);
    });

    test("says the project could not be opened when the retrieved file cannot be", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: p.join(tempDir.path, "missing.ocpt"),
      );
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

      await submitAndWait(bloc);

      expect(bloc.state.joinFailure, OcptJoinFailure.openFailed);
      expect(bloc.state.joinSucceeded, isFalse);
    });

    test("is forgotten, with its invite, when the failure is closed", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..failWith = OcptSyncFlowStatus.emptyRelay;
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

      await submitAndWait(bloc);
      expect(bloc.state.joinFailure, isNotNull);

      bloc.add(const OcptJoiningFailureClosedEvent());
      await pumpEventQueue();

      expect(bloc.state.joinFailure, isNull);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.invite, isNull);

      bloc.add(const OcptJoiningRetryRequestedEvent(destinationConfirmButtonText: "Join here"));
      await pumpEventQueue();
      expect(manager.joinCallCount, 1);
    });

    test("is not a join failure when the text is not an invite at all", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      );
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

      bloc.add(
        const OcptJoiningManualSubmittedEvent(
          inviteLinkText: "nonsense",
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      expect(bloc.state.joinFailed, isTrue);
      expect(bloc.state.joinFailure, isNull);
    });
  });

  group("a download that cannot reach the relay", () {
    /// Submit [validInviteLink] to [bloc] as a manual entry.
    void submit(OcptJoiningBloc bloc) => bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );

    test("is tried again after each delay, then fails once the last attempt did", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..failWith = OcptSyncFlowStatus.unreachable;
      final bloc = buildBloc(
        manager: manager,
        routerManager: _RecordingRouterManager(),
        retryDelays: const [Duration(milliseconds: 1), Duration(milliseconds: 1), Duration.zero],
      );

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinFailed);

      expect(manager.joinCallCount, 4);
      expect(bloc.state.isRetrying, isFalse);
      expect(bloc.state.isJoining, isFalse);
    });

    test("succeeds as soon as an attempt does", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = buildBloc(
        manager: manager,
        routerManager: _RecordingRouterManager(),
        retryDelays: const [Duration(milliseconds: 1), Duration(milliseconds: 1)],
      );

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.isRetrying, isFalse);
    });

    test("keeps the downloading step, flagged as trying again, while it waits", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = buildBloc(
        manager: manager,
        routerManager: _RecordingRouterManager(),
        retryDelays: const [Duration(milliseconds: 30)],
      );
      final seen = <(OcptJoinStep?, bool)>[];
      final subscription = bloc.stream.listen(
        (state) => seen.add((state.joinStep, state.isRetrying)),
      );
      addTearDown(subscription.cancel);

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(seen, contains((OcptJoinStep.downloading, true)));
      expect(seen.where((entry) => entry.$1 == OcptJoinStep.connecting && entry.$2), isEmpty);
    });

    for (final status in [
      OcptSyncFlowStatus.rejected,
      OcptSyncFlowStatus.emptyRelay,
      OcptSyncFlowStatus.snapshotFailed,
    ]) {
      test("is not tried again for ${status.name}", () async {
        final manager = _FakeSyncManager(
          pairingService: pairingService,
          joinResultPath: joinedProjectPath,
        )..failWith = status;
        final bloc = buildBloc(
          manager: manager,
          routerManager: _RecordingRouterManager(),
          retryDelays: const [Duration.zero, Duration.zero, Duration.zero],
        );

        submit(bloc);
        await bloc.stream.firstWhere((state) => state.joinFailed);
        await pumpEventQueue();

        expect(manager.joinCallCount, 1);
      });
    }

    test("is tried again at once when the app returns to the foreground", () async {
      final lifeCycle = _FakeAppLifeCycleManager();
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = buildBloc(
        manager: manager,
        routerManager: _RecordingRouterManager(),
        lifeCycleManager: lifeCycle,
        retryDelays: const [Duration(hours: 1)],
      );

      submit(bloc);
      await pumpEventQueue();
      expect(manager.joinCallCount, 1);
      expect(bloc.state.isRetrying, isTrue);

      lifeCycle.emit(AppLifecycleState.paused);
      await pumpEventQueue();
      expect(manager.joinCallCount, 1);

      lifeCycle.emit(AppLifecycleState.resumed);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
    });

    test("is tried again at once when the app was away while it failed", () async {
      final lifeCycle = _FakeAppLifeCycleManager();
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
        whileJoining: () async {
          if (lifeCycle._controller.hasListener) {
            lifeCycle.emit(AppLifecycleState.paused);
            await pumpEventQueue();
            lifeCycle.emit(AppLifecycleState.resumed);
            await pumpEventQueue();
          }
        },
      )..answers.addAll([OcptSyncFlowStatus.unreachable, OcptSyncFlowStatus.ok]);
      final bloc = buildBloc(
        manager: manager,
        routerManager: _RecordingRouterManager(),
        lifeCycleManager: lifeCycle,
        retryDelays: const [Duration(hours: 1)],
      );

      submit(bloc);
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(manager.joinCallCount, 2);
    });

    test("stops being tried again when the user cancels", () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      )..failWith = OcptSyncFlowStatus.unreachable;
      final bloc = buildBloc(
        manager: manager,
        routerManager: _RecordingRouterManager(),
        retryDelays: const [Duration(hours: 1)],
      );

      submit(bloc);
      await pumpEventQueue();
      expect(bloc.state.isRetrying, isTrue);

      bloc.add(const OcptJoiningCancelledEvent());
      await pumpEventQueue();

      expect(manager.joinCallCount, 1);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.isRetrying, isFalse);
      expect(bloc.state.joinFailed, isFalse);
    });
  });

  group("a project already on this device", () {
    /// Submit [validInviteLink] to [bloc] as a manual entry, and wait for the answer.
    Future<void> submitAndWait(OcptJoiningBloc bloc) async {
      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();
    }

    test("stops the join to ask, with no failure", () async {
      final manager =
          _FakeSyncManager(pairingService: pairingService, joinResultPath: joinedProjectPath)
            ..existingProjectPath = joinedProjectPath
            ..answers.add(OcptSyncFlowStatus.alreadyHere);
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

      await submitAndWait(bloc);

      expect(bloc.state.existingProjectPath, joinedProjectPath);
      expect(bloc.state.isJoining, isFalse);
      expect(bloc.state.joinFailed, isFalse);
      expect(bloc.state.joinFailure, isNull);
      expect(manager.joinCallCount, 1);
    });

    test("is paired with the invite and opened, straight into the workspace", () async {
      final manager =
          _FakeSyncManager(pairingService: pairingService, joinResultPath: joinedProjectPath)
            ..existingProjectPath = joinedProjectPath
            ..answers.add(OcptSyncFlowStatus.alreadyHere);
      final routerManager = _RecordingRouterManager();
      final bloc = buildBloc(manager: manager, routerManager: routerManager);
      await submitAndWait(bloc);

      bloc.add(const OcptJoiningOpenExistingRequestedEvent());
      await pumpEventQueue();

      expect(manager.pairedExistingPaths, [joinedProjectPath]);
      expect(projectsManager.currentProject?.path, joinedProjectPath);
      expect(routerManager.replacedRoute, OcptRoute.workspace);
      expect(bloc.state.existingProjectPath, isNull);
      expect(bloc.state.isJoining, isFalse);
      expect(manager.joinCallCount, 1);
    });

    test("is deleted and joined again once the replacement is confirmed", () async {
      final existingFolder = Directory(p.join(tempDir.path, "Shared Movie"))..createSync();
      final existingPath = p.join(existingFolder.path, "Shared Movie.ocpt");
      File(existingPath).writeAsStringSync("the copy on this device");
      final manager =
          _FakeSyncManager(pairingService: pairingService, joinResultPath: joinedProjectPath)
            ..existingProjectPath = existingPath
            ..answers.addAll([OcptSyncFlowStatus.alreadyHere, OcptSyncFlowStatus.ok]);
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());
      await submitAndWait(bloc);
      expect(existingFolder.existsSync(), isTrue);

      bloc.add(const OcptJoiningReplaceConfirmedEvent(destinationConfirmButtonText: "Join here"));
      await bloc.stream.firstWhere((state) => state.joinSucceeded);

      expect(existingFolder.existsSync(), isFalse);
      expect(manager.joinCallCount, 2);
      expect(bloc.state.existingProjectPath, isNull);
    });

    test("is left alone when the question is closed", () async {
      final existingFolder = Directory(p.join(tempDir.path, "Shared Movie"))..createSync();
      final existingPath = p.join(existingFolder.path, "Shared Movie.ocpt");
      File(existingPath).writeAsStringSync("the copy on this device");
      final manager =
          _FakeSyncManager(pairingService: pairingService, joinResultPath: joinedProjectPath)
            ..existingProjectPath = existingPath
            ..answers.add(OcptSyncFlowStatus.alreadyHere);
      final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());
      await submitAndWait(bloc);

      bloc.add(const OcptJoiningFailureClosedEvent());
      await pumpEventQueue();

      expect(bloc.state.existingProjectPath, isNull);
      expect(existingFolder.existsSync(), isTrue);
      expect(manager.pairedExistingPaths, isEmpty);
    });
  });

  test("a valid scanned invite joins the project just like a manual submission", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    final invite = OcptRelayInvite(
      relayBaseUri: Uri.parse(relayBaseUri),
      projectId: "project-abc",
      token: "token-1",
    );
    bloc.add(
      OcptJoiningInviteScannedEvent(
        invite.toInviteString(),
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 1);
    expect(bloc.state.joinFailed, isFalse);
    expect(bloc.state.joinSucceeded, isTrue);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });

  test("OcptJoiningOpenRequestedEvent replaces the Rejoindre screen with the workspace", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();
    expect(bloc.state.joinSucceeded, isTrue);
    expect(routerManager.replacedRoute, isNull);

    bloc.add(const OcptJoiningOpenRequestedEvent());
    await pumpEventQueue();

    expect(routerManager.replacedRoute, OcptRoute.workspace);
    expect(routerManager.pushedRoute, isNull);
  });

  test("cancelling mid-join stops it, with no success and no navigation", () async {
    final joinGate = Completer<void>();
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
      whileJoining: () => joinGate.future,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(bloc.state.isJoining, isTrue);
    expect(bloc.state.joinStep, OcptJoinStep.downloading);

    bloc.add(const OcptJoiningCancelledEvent());
    await pumpEventQueue();

    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinStep, isNull);
    expect(bloc.state.joinSucceeded, isFalse);
    expect(bloc.state.joinFailed, isFalse);

    // The underlying (un-cancellable) join keeps running and eventually finishes, but the bail-out
    // in `_join` means none of that is ever reported: no success, no failure, no navigation.
    joinGate.complete();
    await pumpEventQueue();

    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinSucceeded, isFalse);
    expect(bloc.state.joinFailed, isFalse);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });

  test("a malformed manual entry surfaces an error without ever calling the relay", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningManualSubmittedEvent(
        inviteLinkText: "not an invite link at all",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinFailed, isTrue);
    expect(routerManager.pushedRoute, isNull);
    expect(projectsManager.currentProject, isNull);
  });

  test("an empty manual field surfaces an error without ever calling the relay", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningManualSubmittedEvent(
        inviteLinkText: "",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.joinFailed, isTrue);
  });

  test("a bad scanned string surfaces an error without ever calling the relay", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningInviteScannedEvent(
        "this is not a QR code this app understands",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinFailed, isTrue);
    expect(routerManager.pushedRoute, isNull);
  });

  test("a scanned invite whose query is not valid UTF-8 fails without throwing", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final bloc = buildBloc(manager: manager, routerManager: _RecordingRouterManager());

    bloc.add(
      const OcptJoiningInviteScannedEvent(
        "ocpt://join?r=%FF&p=x&t=y",
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(manager.joinCallCount, 0);
    expect(bloc.state.joinFailed, isTrue);
  });

  test("dismissing the error clears the flag", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      const OcptJoiningInviteScannedEvent("garbage", destinationConfirmButtonText: "Join here"),
    );
    await pumpEventQueue();
    expect(bloc.state.joinFailed, isTrue);

    bloc.add(const OcptJoiningErrorDismissedEvent());
    await pumpEventQueue();
    expect(bloc.state.joinFailed, isFalse);
  });

  test("the busy state is set for the whole time a join is in flight", () async {
    final joinGate = Completer<void>();
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
      whileJoining: () => joinGate.future,
    );
    final routerManager = _RecordingRouterManager();
    final bloc = buildBloc(manager: manager, routerManager: routerManager);

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(bloc.state.isJoining, isTrue);
    expect(bloc.state.joinFailed, isFalse);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);

    joinGate.complete();
    await pumpEventQueue();

    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinSucceeded, isTrue);
    // Still no navigation on its own — see "OcptJoiningOpenRequestedEvent replaces..." above.
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });

  test(
    "on mobile, resolves the destination through the projects manager's own new-projects folder, "
    "with no dialog to cancel",
    () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      );
      final routerManager = _RecordingRouterManager();
      final bloc = buildBloc(manager: manager, routerManager: routerManager);

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      // Nothing asks where to put the project: the join runs straight through to the fake relay,
      // into the projects manager's own new-projects folder.
      expect(manager.joinCallCount, 1);
      expect(manager.lastParentDirectoryPath, tempDir.path);
      expect(bloc.state.joinSucceeded, isTrue);
    },
  );

  test(
    "on desktop, the picked folder is used and labelled with the given confirm button text",
    () async {
      final manager = _FakeSyncManager(
        pairingService: pairingService,
        joinResultPath: joinedProjectPath,
      );
      final routerManager = _RecordingRouterManager();
      final saveLocationService = _RecordingSaveLocationService(directoryAnswer: tempDir.path);
      final bloc = buildBloc(
        manager: manager,
        routerManager: routerManager,
        exportManager: _FakeExportManager(
          isMobile: false,
          saveLocationService: saveLocationService,
        ),
      );

      bloc.add(
        OcptJoiningManualSubmittedEvent(
          inviteLinkText: validInviteLink,
          destinationConfirmButtonText: "Join here",
        ),
      );
      await pumpEventQueue();

      expect(saveLocationService.askCount, 1);
      expect(saveLocationService.lastConfirmButtonText, "Join here");
      expect(manager.joinCallCount, 1);
      expect(manager.lastParentDirectoryPath, tempDir.path);
      expect(bloc.state.joinSucceeded, isTrue);
    },
  );

  test("on desktop, cancelling the folder picker cancels the join with no error", () async {
    final manager = _FakeSyncManager(
      pairingService: pairingService,
      joinResultPath: joinedProjectPath,
    );
    final routerManager = _RecordingRouterManager();
    final saveLocationService = _RecordingSaveLocationService();
    final bloc = buildBloc(
      manager: manager,
      routerManager: routerManager,
      exportManager: _FakeExportManager(isMobile: false, saveLocationService: saveLocationService),
    );

    bloc.add(
      OcptJoiningManualSubmittedEvent(
        inviteLinkText: validInviteLink,
        destinationConfirmButtonText: "Join here",
      ),
    );
    await pumpEventQueue();

    expect(saveLocationService.askCount, 1);
    expect(manager.joinCallCount, 0);
    expect(bloc.state.isJoining, isFalse);
    expect(bloc.state.joinFailed, isFalse);
    expect(bloc.state.joinSucceeded, isFalse);
    expect(routerManager.pushedRoute, isNull);
    expect(routerManager.replacedRoute, isNull);
  });
}
