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
import 'package:open_cine_prod_tools/ui/pages/joining/joining_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';

/// The method channel `flutter_secure_storage` talks over — mirrors `sharing_bloc_test.dart`'s own
/// mock, which this file's [OcptPairingService] needs the exact same wiring for (never actually
/// exercised: every fake [OcptSyncManager] below stubs `joinFromRelay` before it would touch it).
const secureStorageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// Back the platform secure storage channel with [store], so no real keychain is needed.
void mockSecureStorage(Map<String, String> store) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    secureStorageChannel,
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
class TestProjectsManager extends OcptProjectsManager {
  /// The directory [newProjectsDirectory] and [suggestedProjectsDirectory] always resolve to.
  final Directory directory;

  /// Class constructor
  TestProjectsManager({required this.directory, super.propertiesManager, super.appLanguageCode});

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
class FakeSyncManager extends OcptSyncManager {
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

  /// What [isSecureStorageAvailable] answers, or null to ask the real secrets manager.
  bool? secureStorageAvailable;

  /// The project file [joinFromRelay] answers with when it answers that the project is already
  /// here.
  String? existingProjectPath;

  /// The project files [pairExistingProject] was asked to pair.
  final List<String> pairedExistingPaths = [];

  /// Answer with [secureStorageAvailable] when set, or with what the real secrets manager says.
  @override
  bool get isSecureStorageAvailable => secureStorageAvailable ?? super.isSecureStorageAvailable;

  /// Class constructor
  FakeSyncManager({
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
    required String projectId,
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
/// `StubPlatformManager` already is.
class StubPlatformManager extends PlatformManager {
  /// Whether this double stands for a mobile platform.
  @override
  final bool isMobile;

  /// Class constructor
  StubPlatformManager({required this.isMobile});
}

/// A save location service answering [directoryAnswer] without ever showing a native folder
/// picker, and recording that it was asked — a null answer is the user cancelling the dialog.
class RecordingSaveLocationService extends OcptSaveLocationService {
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
  RecordingSaveLocationService({this.directoryAnswer}) : super(logger: const SilentLogger());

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
class FakeExportManager extends OcptExportManager {
  /// Class constructor
  FakeExportManager({bool isMobile = true, super.saveLocationService})
    : super(
        fileSelectorManager: FileSelectorManager(),
        platformManager: StubPlatformManager(isMobile: isMobile),
      );
}

/// An app life cycle manager whose states a test pushes through [emit], with no widgets binding
/// underneath it.
class FakeAppLifeCycleManager extends AppLifeCycleManager {
  /// The controller [lifeCycleStream] comes from.
  final StreamController<AppLifecycleState?> _controller = StreamController.broadcast();

  /// Answer with the stream the test drives.
  @override
  Stream<AppLifecycleState?> get lifeCycleStream => _controller.stream;

  /// Tell whether something is listening to [lifeCycleStream].
  bool get hasListener => _controller.hasListener;

  /// Tell the listeners the app is now in [state].
  void emit(AppLifecycleState state) => _controller.add(state);
}

/// A router manager whose [push]/[replace] only record the route they were called with — this
/// bloc's own tests don't build a real GoRouter for it to operate on, exactly
/// `home_bloc_test_doubles.dart`'s own `RecordingRouterManager`.
class RecordingRouterManager extends OcptRouterManager {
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

/// The shared fixture of the joining bloc tests: the managers, the temporary directory and the
/// project a relay would hand back, set up and torn down around each test.
class JoiningBlocHarness {
  /// The address of the relay the invites point at.
  static const relayBaseUri = 'https://relay.example.org/';

  /// The properties manager the secrets and projects managers read.
  late OcptPropertiesManager propertiesManager;

  /// The pairing service handed to the fake sync managers.
  late OcptPairingService pairingService;

  /// The in-memory secure storage backing the pairing service.
  late Map<String, String> secureStore;

  /// The directory holding the projects of a test.
  late Directory tempDir;

  /// The projects manager the bloc opens the joined project through.
  late OcptProjectsManager projectsManager;

  /// The path of the project a relay would hand back.
  late String joinedProjectPath;

  /// A well-formed invite link, exactly what "Copy the invite link" on the Partager screen would
  /// hand over and a manual submission pastes back — built through [OcptRelayInvite.toInviteString]
  /// rather than typed out, so it stays valid if the encoding ever changes.
  String get validInviteLink => OcptRelayInvite(
    relayBaseUri: Uri.parse(relayBaseUri),
    projectId: "project-abc",
    token: "token-1",
  ).toInviteString();

  /// Register the set up and tear down of the fixture on the test being declared.
  void register() {
    setUpAll(() async {
      // OcptGlobalManager, OcptConfigManager, OcptPropertiesManager and OcptProjectsManager all log
      // through appLogger(), which requires a global manager instance to be set; merely accessing
      // it creates the (otherwise unused) singleton, exactly as `sharing_bloc_test.dart` does.
      OcptGlobalManager.instance;

      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      propertiesManager = OcptPropertiesManager();
      await propertiesManager.initLifeCycle();

      final configManager = OcptConfigManager();
      await configManager.initLifeCycle();

      secureStore = {};
      mockSecureStorage(secureStore);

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
      projectsManager = TestProjectsManager(
        directory: tempDir,
        propertiesManager: propertiesManager,
        appLanguageCode: () => "en",
      );
      await projectsManager.initLifeCycle();

      // Stands in for the project a relay would hand back: written directly through the real
      // create path (never through the relay/snapshot machinery, which `FakeSyncManager` stubs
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
  }

  /// Build an [OcptJoiningBloc] over [manager], recording every route [routerManager] is pushed
  /// to.
  OcptJoiningBloc buildBloc({
    required FakeSyncManager manager,
    required RecordingRouterManager routerManager,
    OcptExportManager? exportManager,
    AppLifeCycleManager? lifeCycleManager,
    List<Duration> retryDelays = const [],
  }) {
    final bloc = OcptJoiningBloc(
      syncManager: manager,
      projectsManager: projectsManager,
      routerManager: routerManager,
      exportManager: exportManager ?? FakeExportManager(),
      appLifeCycleManager: lifeCycleManager,
      retryDelays: retryDelays,
    );
    addTearDown(bloc.close);
    return bloc;
  }
}
