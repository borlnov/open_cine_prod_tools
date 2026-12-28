// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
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
import 'package:open_cine_prod_tools/ui/pages/joining/joining_state.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_view.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/widgets/ocpt_joining_manual_view.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/widgets/ocpt_joining_scanner_view.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/widgets/ocpt_joining_status_overlay.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The navigator [_wrapWithLocalization] mounts, so [_RecordingRouterManager.pop] can close a
/// dialog opened through `showDialog` exactly as the real `GoRouter.pop` would.
final _navigatorKey = GlobalKey<NavigatorState>();

/// Wraps [child] with the app theme and the localization delegates so `Tr.of` lookups resolve in
/// tests, exactly as `sharing_page_test.dart` already does.
Widget _wrapWithLocalization(Widget child) => MaterialApp(
  navigatorKey: _navigatorKey,
  theme: ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: child,
);

/// A secrets manager nothing ever asks for a secret: the join this page's tests run is stubbed
/// before it would touch one.
class _UnusedSecretsManager extends OcptSecretsManager {
  /// Class constructor
  _UnusedSecretsManager({required super.propertiesGetter, required super.confGetter});
}

/// An [OcptSyncManager] whose [joinFromRelay] fails immediately rather than reaching the real
/// network — this page's own tests only care that pressing "Rejoindre" doesn't crash the widget
/// tree, exactly what `joining_bloc_test.dart`'s own `_FakeSyncManager` exists to cover more
/// thoroughly (its stub instead returns a real path, which none of these tests need).
class _FailFastSyncManager extends OcptSyncManager {
  /// How many times [joinFromRelay] was called.
  int joinCallCount = 0;

  /// Class constructor
  _FailFastSyncManager()
    : super(
        pairingService: OcptPairingService(
          logger: const SilentLogger(),
          secretsManager: _UnusedSecretsManager(
            propertiesGetter: () => throw UnimplementedError(),
            confGetter: () => throw UnimplementedError(),
          ),
        ),
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      );

  /// Answer that the relay is unreachable.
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

    return const ResultWithStatus(status: OcptSyncFlowStatus.unreachable);
  }
}

/// A [PlatformManager] whose [isMobile] is stubbed to true, so [_joiningExportManager] never
/// actually reaches a real native dialog — none of this page's own tests exercise the desktop
/// save/folder dialogs themselves, that being `joining_bloc_test.dart`'s own job.
class _StubPlatformManager extends PlatformManager {
  /// Whether this double stands for a mobile platform.
  @override
  final bool isMobile;

  /// Class constructor
  _StubPlatformManager({required this.isMobile});
}

/// The export manager every [OcptJoiningBloc] built below is given: real, but reporting
/// [OcptExportManager.isMobile] true, so a test that submits a join never touches a real native
/// folder-picker dialog `flutter test` cannot show.
OcptExportManager _joiningExportManager() => OcptExportManager(
  fileSelectorManager: FileSelectorManager(),
  platformManager: _StubPlatformManager(isMobile: true),
);

/// A projects manager whose [newProjectsDirectory] answers the system temporary directory without
/// asking `path_provider`, which never answers under a plain `flutter test` run: the join a test
/// submits resolves its folder through it before reaching [_FailFastSyncManager].
class _TestProjectsManager extends OcptProjectsManager {
  /// The project files [deleteProjectCopy] was asked to delete, in order.
  final List<String> deletedPaths = [];

  /// Class constructor
  _TestProjectsManager({super.propertiesManager}) : super(appLanguageCode: () => "en");

  /// Record the path, and delete its folder without the project open or the recent projects the
  /// real one looks at, which a manager never initialised has none of.
  @override
  Future<void> deleteProjectCopy(String projectFilePath) async {
    deletedPaths.add(projectFilePath);
    Directory(p.dirname(projectFilePath)).deleteSync(recursive: true);
  }

  /// Answer with the system temporary directory.
  @override
  Future<Directory> newProjectsDirectory() async => Directory.systemTemp;
}

/// An [OcptJoiningBloc] whose own protected `emit` is exposed as [pushTestState] — used to drive
/// `OcptJoiningView` straight to a chosen [OcptJoiningState] with no real join (and no camera)
/// involved at all, exactly what the blocking overlay's own tests need to reach the busy and
/// success states without wiring up the whole relay/snapshot machinery `joining_bloc_test.dart`
/// already covers on its own.
class _TestableJoiningBloc extends OcptJoiningBloc {
  /// Class constructor
  _TestableJoiningBloc({
    required OcptSyncManager syncManager,
    required OcptProjectsManager projectsManager,
    required OcptRouterManager routerManager,
  }) : super(
         syncManager: syncManager,
         projectsManager: projectsManager,
         routerManager: routerManager,
         exportManager: _joiningExportManager(),
         retryDelays: const [],
       );

  /// Pushes [state] directly onto the bloc's own stream, bypassing every event handler.
  void pushTestState(OcptJoiningState state) => emit(state);
}

/// A router manager whose [replace] only records the route it was called with — this page's own
/// tests don't build a real GoRouter for it to operate on, exactly `joining_bloc_test.dart`'s own
/// `_RecordingRouterManager`.
class _RecordingRouterManager extends OcptRouterManager {
  /// The last route [replace] was called with, or null if it never was.
  OcptRoute? replacedRoute;

  /// Pop the route of the test's own navigator, when it can pop, so a dialog genuinely closes.
  @override
  void pop<Y extends Object?>([Y? result]) {
    final navigator = _navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop(result);
    }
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

/// An invite for the states these tests push.
final _invite = OcptRelayInvite(
  relayBaseUri: Uri.parse("https://relay.example.org/"),
  projectId: "project-abc",
  token: "token-1",
);

/// Run the tests of the joining page.
void main() {
  late OcptPropertiesManager propertiesManager;

  setUpAll(() async {
    // OcptGlobalManager and OcptPropertiesManager both log through appLogger(), which requires a
    // global manager instance to be set; merely accessing it creates the (otherwise unused)
    // singleton, exactly as `sharing_page_test.dart` does.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();

    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    managers.registerSingleton<OcptRouterManager>(_RecordingRouterManager());

    // `OcptJoiningView` reads this directly (not through the bloc) to pick its default tab and to
    // gate the real camera scanner off desktop — registered here as a plain desktop instance,
    // exactly as every other export/platform-gated test of this app leaves it: never mobile.
    if (managers.isRegistered<PlatformManager>()) {
      await managers.unregister<PlatformManager>();
    }
    managers.registerSingleton<PlatformManager>(PlatformManager());
  });

  /// Pumps [OcptJoiningView] backed by a bare [OcptJoiningBloc] — one of these tests does submit a
  /// manual entry, so [_FailFastSyncManager] is what keeps that off the real network, and
  /// [OcptProjectsManager] is built with the lightest possible wiring, exactly like its own "no
  /// `globalGetIt()` needed at all" test constructions.
  Future<void> pumpView(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final bloc = OcptJoiningBloc(
      syncManager: _FailFastSyncManager(),
      projectsManager: _TestProjectsManager(propertiesManager: propertiesManager),
      routerManager: OcptRouterManager(),
      exportManager: _joiningExportManager(),
      retryDelays: const [],
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        BlocProvider<OcptJoiningBloc>.value(value: bloc, child: const OcptJoiningView()),
      ),
    );
    // Bounded pumps rather than `pumpAndSettle()`: the segmented control and the manual form
    // animate in on first build, and the busy state (not reached by these tests) would otherwise
    // draw an indeterminate spinner that keeps scheduling frames forever
    // (`compact-breakpoint-vs-default-test-surface`'s own sibling pitfall).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets("renders the manual entry tab by default, with no overflow, on desktop", (
    tester,
  ) async {
    await pumpView(tester);

    expect(find.byType(OcptJoiningManualView), findsOneWidget);
    expect(find.byType(OcptJoiningScannerView), findsNothing);
    expect(tester.takeException(), isNull);

    final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));
    expect(find.text(tr.joiningPageTitle), findsOneWidget);
    expect(find.text(tr.joiningTabScanner), findsOneWidget);
    expect(find.text(tr.joiningTabManual), findsOneWidget);
    expect(find.text(tr.joiningManualCardTitle), findsOneWidget);
    expect(find.text(tr.joiningInviteLinkHelperText), findsOneWidget);
    expect(find.text(tr.joiningJoinAction), findsOneWidget);
  });

  testWidgets("pasting an invite link and pressing Join submits it, with no overflow", (
    tester,
  ) async {
    await pumpView(tester);

    final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));
    final inviteLink = OcptRelayInvite(
      relayBaseUri: Uri.parse("https://relay.example.org/"),
      projectId: "project-abc",
      token: "token-1",
    ).toInviteString();

    await tester.enterText(find.byType(TextField), inviteLink);
    await tester.tap(find.text(tr.joiningJoinAction));
    // A bounded pump only: `_FailFastSyncManager.joinFromRelay` answers a failure straight away,
    // which `OcptJoiningBloc._join` catches and reports as `OcptJoiningState.joinFailed` — this
    // test only cares that submitting doesn't overflow or crash the widget tree, not about that
    // failure itself.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
  });

  testWidgets("switching to the scanner tab shows the camera-unavailable card on desktop", (
    tester,
  ) async {
    await pumpView(tester);

    final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));
    await tester.tap(find.text(tr.joiningTabScanner));
    await tester.pump();

    expect(find.byType(OcptJoiningScannerView), findsNothing);
    expect(find.byType(OcptJoiningManualView), findsNothing);
    expect(find.text(tr.joiningScannerUnavailableTitle), findsOneWidget);
    expect(find.text(tr.joiningScannerUnavailableMessage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a card replaces the forms when the secure storage is unavailable", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final bloc = _TestableJoiningBloc(
      syncManager: OcptSyncManager(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      ),
      projectsManager: _TestProjectsManager(propertiesManager: propertiesManager),
      routerManager: OcptRouterManager(),
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        BlocProvider<OcptJoiningBloc>.value(value: bloc, child: const OcptJoiningView()),
      ),
    );
    await tester.pump();
    final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));
    expect(find.text(tr.secureStorageUnavailableTitle), findsNothing);
    expect(find.byType(OcptJoiningManualView), findsOneWidget);

    bloc.pushTestState(bloc.state.copyWithSecureStorage(isAvailable: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(tr.secureStorageUnavailableTitle), findsOneWidget);
    expect(find.text(tr.secureStorageUnavailableMessage), findsOneWidget);
    expect(find.text(tr.secureStorageUnavailableWorkaround), findsOneWidget);
    expect(find.byType(OcptJoiningManualView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the overlay says it is trying again while the download is retried", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final bloc = _TestableJoiningBloc(
      syncManager: OcptSyncManager(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      ),
      projectsManager: _TestProjectsManager(propertiesManager: propertiesManager),
      routerManager: OcptRouterManager(),
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        BlocProvider<OcptJoiningBloc>.value(value: bloc, child: const OcptJoiningView()),
      ),
    );
    await tester.pump();
    final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));

    bloc.pushTestState(bloc.state.copyWithJoinStarted(_invite).copyWithDownloading());
    await tester.pump();
    await tester.pump();
    expect(find.text(tr.joiningRetrying), findsNothing);

    bloc.pushTestState(bloc.state.copyWithRetrying());
    await tester.pump();
    await tester.pump();

    expect(find.text(tr.joiningStepDownloading), findsOneWidget);
    expect(find.text(tr.joiningRetrying), findsOneWidget);
    expect(find.text(tr.joiningCancelAction), findsOneWidget);
  });

  group("the failure overlay", () {
    /// Pump the view with a bloc whose state was pushed to fail for [failure], and answer the
    /// manager counting the joins the "Réessayer" button runs.
    Future<(_TestableJoiningBloc, _FailFastSyncManager)> pumpFailed(
      WidgetTester tester,
      OcptJoinFailure failure,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final manager = _FailFastSyncManager();
      final bloc = _TestableJoiningBloc(
        syncManager: manager,
        projectsManager: _TestProjectsManager(propertiesManager: propertiesManager),
        routerManager: OcptRouterManager(),
      );
      addTearDown(bloc.close);
      await tester.pumpWidget(
        _wrapWithLocalization(
          BlocProvider<OcptJoiningBloc>.value(value: bloc, child: const OcptJoiningView()),
        ),
      );
      await tester.pump();

      bloc.pushTestState(bloc.state.copyWithJoinStarted(_invite).copyWithJoinFailed(failure));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      return (bloc, manager);
    }

    for (final (failure, title, message) in [
      (
        OcptJoinFailure.unreachable,
        (Tr tr) => tr.joiningFailureUnreachableTitle,
        (Tr tr) => tr.joiningFailureUnreachableMessage,
      ),
      (
        OcptJoinFailure.rejected,
        (Tr tr) => tr.joiningFailureRejectedTitle,
        (Tr tr) => tr.joiningFailureRejectedMessage,
      ),
      (
        OcptJoinFailure.emptyRelay,
        (Tr tr) => tr.joiningFailureEmptyRelayTitle,
        (Tr tr) => tr.joiningFailureEmptyRelayMessage,
      ),
      (
        OcptJoinFailure.snapshotUnreadable,
        (Tr tr) => tr.joiningFailureSnapshotTitle,
        (Tr tr) => tr.joiningFailureSnapshotMessage,
      ),
      (
        OcptJoinFailure.openFailed,
        (Tr tr) => tr.joiningFailureOpenTitle,
        (Tr tr) => tr.joiningFailureOpenMessage,
      ),
      (
        OcptJoinFailure.secureStorageUnavailable,
        (Tr tr) => tr.joiningFailureSecureStorageTitle,
        (Tr tr) => tr.joiningFailureSecureStorageMessage,
      ),
      (
        OcptJoinFailure.unexpected,
        (Tr tr) => tr.joiningFailureUnexpectedTitle,
        (Tr tr) => tr.joiningFailureUnexpectedMessage,
      ),
    ]) {
      testWidgets("words the ${failure.name} failure and offers both buttons", (tester) async {
        await pumpFailed(tester, failure);

        final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));
        expect(find.text(title(tr)), findsOneWidget);
        expect(find.text(message(tr)), findsOneWidget);
        expect(find.text(tr.joiningFailureCloseAction), findsOneWidget);
        expect(find.text(tr.joiningFailureRetryAction), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets("stays on screen, with no notice, until it is closed", (tester) async {
      final (bloc, _) = await pumpFailed(tester, OcptJoinFailure.unreachable);
      final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));

      expect(find.byType(SnackBar), findsNothing);
      expect(find.text(tr.joiningErrorMessage), findsNothing);

      await tester.tap(find.text(tr.joiningFailureCloseAction));
      await tester.pump();
      await tester.pump();

      expect(bloc.state.joinFailure, isNull);
      expect(find.byType(OcptJoiningStatusOverlay), findsNothing);
    });

    testWidgets("runs the same invite again on Try again", (tester) async {
      final (bloc, manager) = await pumpFailed(tester, OcptJoinFailure.rejected);
      final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));

      await tester.tap(find.text(tr.joiningFailureRetryAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(manager.joinCallCount, 1);
      expect(bloc.state.joinFailure, OcptJoinFailure.unreachable);
    });
  });

  group("the already-here overlay", () {
    testWidgets("asks through the confirm dialog before deleting the copy on Replace", (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final folder = Directory.systemTemp.createTempSync("ocpt_joining_already_here_");
      addTearDown(() async {
        if (folder.existsSync()) {
          await folder.delete(recursive: true);
        }
      });
      final existingPath = "${folder.path}/Shared.ocpt";
      File(existingPath).writeAsStringSync("the copy on this device");

      final manager = _FailFastSyncManager();
      final projectsManager = _TestProjectsManager(propertiesManager: propertiesManager);
      final bloc = _TestableJoiningBloc(
        syncManager: manager,
        projectsManager: projectsManager,
        routerManager: OcptRouterManager(),
      );
      addTearDown(bloc.close);
      await tester.pumpWidget(
        _wrapWithLocalization(
          BlocProvider<OcptJoiningBloc>.value(value: bloc, child: const OcptJoiningView()),
        ),
      );
      await tester.pump();
      final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));

      bloc.pushTestState(bloc.state.copyWithJoinStarted(_invite).copyWithAlreadyHere(existingPath));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text(tr.joiningAlreadyHereTitle), findsOneWidget);
      expect(find.text(tr.joiningAlreadyHereMessage), findsOneWidget);
      expect(find.text(tr.joiningOpenAction), findsOneWidget);
      expect(find.text(tr.joiningAlreadyHereReplaceAction), findsOneWidget);
      expect(find.text(tr.joiningFailureCloseAction), findsOneWidget);

      await tester.tap(find.text(tr.joiningAlreadyHereReplaceAction));
      await tester.pumpAndSettle();

      expect(find.byType(OcptConfirmDialog), findsOneWidget);
      expect(find.text(tr.joiningReplaceConfirmTitle), findsOneWidget);
      expect(find.text(tr.joiningReplaceConfirmMessage), findsOneWidget);
      expect(projectsManager.deletedPaths, isEmpty);
      expect(Directory(folder.path).existsSync(), isTrue);

      await tester.tap(find.text(tr.joiningCancelAction));
      await tester.pumpAndSettle();

      expect(find.byType(OcptConfirmDialog), findsNothing);
      expect(projectsManager.deletedPaths, isEmpty);
      expect(File(existingPath).existsSync(), isTrue);
      expect(bloc.state.existingProjectPath, existingPath);

      await tester.tap(find.text(tr.joiningAlreadyHereReplaceAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.joiningReplaceConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // The deletion is real file I/O, which only a real event loop turn lets finish.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(projectsManager.deletedPaths, [existingPath]);
      expect(folder.existsSync(), isFalse);
      expect(manager.joinCallCount, 1);
    });
  });

  testWidgets("the blocking overlay shows while joining and Annuler cancels it", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final bloc = _TestableJoiningBloc(
      syncManager: OcptSyncManager(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      ),
      projectsManager: _TestProjectsManager(propertiesManager: propertiesManager),
      routerManager: OcptRouterManager(),
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        BlocProvider<OcptJoiningBloc>.value(value: bloc, child: const OcptJoiningView()),
      ),
    );
    await tester.pump();

    bloc.pushTestState(
      const OcptJoiningState(
        isJoining: true,
        joinFailed: false,
        joinStep: OcptJoinStep.downloading,
        joinSucceeded: false,
        isCancelled: false,
      ),
    );
    // Two pumps: `pushTestState` calls `Bloc.emit` directly (bypassing any event handler's own
    // await chain), so the stream's async delivery to `BlocConsumer`'s subscription needs one pump
    // to flush before the resulting `setState` is itself picked up by a second.
    await tester.pump();
    await tester.pump();

    final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));
    expect(find.byType(OcptJoiningStatusOverlay), findsOneWidget);
    expect(find.text(tr.joiningStepDownloading), findsOneWidget);
    expect(find.text(tr.joiningCancelAction), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text(tr.joiningCancelAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(bloc.state.isJoining, isFalse);
    expect(find.text(tr.joiningCancelAction), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the success state shows Ouvrir, which replaces the workspace", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final routerManager = _RecordingRouterManager();
    final bloc = _TestableJoiningBloc(
      syncManager: OcptSyncManager(
        changesetService: const OcptChangesetService(
          logger: SilentLogger(),
          mergeService: OcptMergeService(logger: SilentLogger()),
        ),
      ),
      projectsManager: _TestProjectsManager(propertiesManager: propertiesManager),
      routerManager: routerManager,
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        BlocProvider<OcptJoiningBloc>.value(value: bloc, child: const OcptJoiningView()),
      ),
    );
    await tester.pump();

    bloc.pushTestState(
      const OcptJoiningState(
        isJoining: false,
        joinFailed: false,
        joinStep: null,
        joinSucceeded: true,
        isCancelled: false,
      ),
    );
    // See the sibling "blocking overlay" test's own comment for why this needs two pumps.
    await tester.pump();
    await tester.pump();

    final tr = Tr.of(tester.element(find.byType(OcptJoiningView)));
    expect(find.text(tr.joiningSuccessTitle), findsOneWidget);
    expect(find.text(tr.joiningOpenAction), findsOneWidget);
    expect(routerManager.replacedRoute, isNull);

    await tester.tap(find.text(tr.joiningOpenAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(routerManager.replacedRoute, OcptRoute.workspace);
    expect(tester.takeException(), isNull);
  });
}
