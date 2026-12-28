// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_barcode/act_barcode.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_config_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_relay_host_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_project_pairing.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_reconcile_outcome.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_host_state.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/hosting_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/sharing_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/sharing/sharing_view.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The method channel `flutter_secure_storage` talks over — `sharing_page_test.dart`'s own mock.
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

/// An in-memory [OcptRemoteStorage] carrying no network at all — `sharing_page_test.dart`'s own
/// fixture, unused by these tests beyond satisfying [OcptSyncManager]'s own constructor.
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

/// An [OcptSyncManager] whose [openRelayRemoteStorage] hands back a fixed fake transport instead of
/// a real relay connection over the network — `sharing_page_test.dart`'s own
/// `_FakeTransportSyncManager`. Its every other method (`loadPairedProjectId`, `presenceRoster`, …)
/// is the real, unpaired-project behaviour, which is all these gating tests need of it.
class _FakeTransportSyncManager extends OcptSyncManager {
  /// Class constructor
  _FakeTransportSyncManager({
    required OcptPairingService super.pairingService,
    super.propertiesManager,
  }) : super(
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
}

/// A fully inert [OcptRelayHostManager]: [state]/[stateStream] never move off
/// [OcptRelayHostStopped], and [startHosting]/[stopHosting]/[reconcileWithUpstream] are never
/// exercised by these gating tests — `hosting_bloc_test.dart`'s own `_FakeHostManager`, trimmed to
/// what a page-level gating test needs.
class _FakeHostManager extends OcptRelayHostManager {
  /// How many times hosting was started.
  int startCalls = 0;

  /// The controller behind [stateStream].
  final _controller = StreamController<OcptRelayHostState>.broadcast();

  /// Report that the host is stopped.
  @override
  OcptRelayHostState get state => const OcptRelayHostStopped();

  /// Emit the host states the test adds to the controller.
  @override
  Stream<OcptRelayHostState> get stateStream => _controller.stream;

  /// Count the start.
  @override
  Future<void> startHosting({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required String projectName,
    required String appVersion,
    required String deviceId,
    int? port,
  }) async {
    startCalls++;
  }

  /// Do nothing.
  @override
  Future<void> stopHosting() async {}

  /// Answer that the reconcile failed, as this test does not exercise it.
  @override
  Future<OcptReconcileOutcome> reconcileWithUpstream(OcptRelayInvite invite) async =>
      const OcptReconcileFailed('not exercised by this test');

  /// Close the controller behind the stream.
  Future<void> disposeStream() => _controller.close();
}

/// A [PlatformManager] whose [isDesktop] is stubbed, so [OcptSharingView]'s own gating can be
/// exercised on either branch without a real platform underneath it — mirrors
/// `ocpt_export_manager_documents_and_write_funnel_test.dart`'s own `_StubPlatformManager`,
/// stubbing `isDesktop` directly rather than `isMobile`/`isLinux`/etc., since that is the one flag
/// the gating actually reads.
class _StubPlatformManager extends PlatformManager {
  /// Whether this double stands for a desktop platform.
  @override
  final bool isDesktop;

  /// Class constructor
  _StubPlatformManager({required this.isDesktop});
}

/// The navigator [_wrapWithLocalization] mounts, so [_PoppingRouterManager.pop] closes a dialog.
final _navigatorKey = GlobalKey<NavigatorState>();

/// A router manager whose [pop] pops [_navigatorKey]'s navigator, as the real router would.
class _PoppingRouterManager extends OcptRouterManager {
  /// Pop the route of the test's own navigator, when it can pop.
  @override
  void pop<Y extends Object?>([Y? result]) {
    final navigator = _navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop(result);
    }
  }
}

/// Wraps [child] with the app theme and the localization delegates so `Tr.of` lookups resolve,
/// exactly `sharing_page_test.dart`'s own `_wrapWithLocalization`.
Widget _wrapWithLocalization(Widget child) => MaterialApp(
  navigatorKey: _navigatorKey,
  theme: ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: child,
);

/// Run the tests of the sharing page hosting.
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptPairingService pairingService;
  late Map<String, String> secureStore;
  late Directory tempDir;
  late OcptProjectsManager projectsManager;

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

    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    managers.registerSingleton<OcptRouterManager>(_PoppingRouterManager());

    tempDir = await Directory.systemTemp.createTemp("ocpt_sharing_page_hosting_test_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();
    await projectsManager.createProject(
      name: "Les Vagues",
      filePath: p.join(tempDir.path, "les-vagues.ocpt"),
    );
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Pumps [OcptSharingView] over both blocs [OcptSharingPage] itself provides, with
  /// [platformManager] and [isReadOnly] injected straight into the view — the same seam
  /// `OcptSyncStatusIndicator`'s own test already uses for the very same "no `globalGetIt()`
  /// registration needed" reason.
  Future<_FakeHostManager> pumpView(
    WidgetTester tester, {
    required PlatformManager platformManager,
    required bool isReadOnly,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final syncManager = _FakeTransportSyncManager(
      pairingService: pairingService,
      propertiesManager: propertiesManager,
    );
    addTearDown(syncManager.stopSyncSession);
    final hostManager = _FakeHostManager();
    addTearDown(hostManager.disposeStream);

    final sharingBloc = OcptSharingBloc(
      projectsManager: projectsManager,
      syncManager: syncManager,
      propertiesManager: propertiesManager,
    );
    addTearDown(sharingBloc.close);
    final hostingBloc = OcptHostingBloc(
      hostManager: hostManager,
      syncManager: syncManager,
      projectsManager: projectsManager,
      propertiesManager: propertiesManager,
    );
    addTearDown(hostingBloc.close);

    await tester.pumpWidget(
      _wrapWithLocalization(
        MultiBlocProvider(
          providers: [
            BlocProvider<OcptSharingBloc>.value(value: sharingBloc),
            BlocProvider<OcptHostingBloc>.value(value: hostingBloc),
          ],
          child: OcptSharingView(platformManager: platformManager, isReadOnly: isReadOnly),
        ),
      ),
    );

    if (sharingBloc.state.isLoading) {
      await sharingBloc.stream.firstWhere((state) => !state.isLoading);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    return hostManager;
  }

  /// Pump the view on a desktop, open the host segment and flip the hosting switch.
  Future<_FakeHostManager> startHostingFromPage(WidgetTester tester) async {
    final hostManager = await pumpView(
      tester,
      platformManager: _StubPlatformManager(isDesktop: true),
      isReadOnly: false,
    );
    final tr = Tr.of(tester.element(find.byType(Scaffold).first));
    await tester.tap(find.text(tr.sharingSegmentHost));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    return hostManager;
  }

  testWidgets("starting to host with no stored name asks for it, stores it and starts", (
    tester,
  ) async {
    final hostManager = await startHostingFromPage(tester);
    final tr = Tr.of(tester.element(find.byType(Scaffold).first));
    expect(find.text(tr.namePromptTitle), findsOneWidget);
    expect(hostManager.startCalls, 0);

    await tester.enterText(find.byType(TextField), "Control tablet");
    await tester.tap(find.text(tr.namePromptContinue));
    await tester.pumpAndSettle();

    expect(await propertiesManager.loadDeviceName(), "Control tablet");
    expect(hostManager.startCalls, 1);
  });

  testWidgets("starting to host with a stored name does not ask", (tester) async {
    await propertiesManager.storeDeviceName("Julie");

    final hostManager = await startHostingFromPage(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(hostManager.startCalls, 1);
  });

  testWidgets("choosing Later still starts hosting, without a name", (tester) async {
    final hostManager = await startHostingFromPage(tester);
    final tr = Tr.of(tester.element(find.byType(Scaffold).first));
    await tester.tap(find.text(tr.namePromptLater));
    await tester.pumpAndSettle();

    expect(await propertiesManager.loadDeviceName(), isNull);
    expect(hostManager.startCalls, 1);
  });

  testWidgets("the segmented button appears on a desktop, writable project", (tester) async {
    await pumpView(
      tester,
      platformManager: _StubPlatformManager(isDesktop: true),
      isReadOnly: false,
    );

    expect(find.byWidgetPredicate((widget) => widget is SegmentedButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the segmented button is absent for a read-only preview", (tester) async {
    await pumpView(
      tester,
      platformManager: _StubPlatformManager(isDesktop: true),
      isReadOnly: true,
    );

    expect(find.byWidgetPredicate((widget) => widget is SegmentedButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the segmented button is absent on a mobile platform", (tester) async {
    await pumpView(
      tester,
      platformManager: _StubPlatformManager(isDesktop: false),
      isReadOnly: false,
    );

    expect(find.byWidgetPredicate((widget) => widget is SegmentedButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  /// Pair the open project with the relay at [relayBaseUri], as hosting or sharing would.
  Future<void> pairWith(Uri relayBaseUri) => pairingService.savePairing(
    database: projectsManager.currentProject!.fileDatabase,
    projectId: "paired-project",
    relayBaseUri: relayBaseUri,
    token: "project-token",
  );

  testWidgets("a project hosted here opens on the hosting segment, with no localhost invite", (
    tester,
  ) async {
    await pairWith(Uri.parse("http://localhost:47600"));
    await pumpView(
      tester,
      platformManager: _StubPlatformManager(isDesktop: true),
      isReadOnly: false,
    );
    final tr = Tr.of(tester.element(find.byType(Scaffold).first));

    expect(find.byType(Switch), findsOneWidget);
    expect(find.text(tr.sharingHostedHereTitle), findsNothing);

    await tester.tap(find.text(tr.sharingSegmentRemote));
    await tester.pumpAndSettle();

    expect(find.text(tr.sharingHostedHereTitle), findsOneWidget);
    expect(find.byType(QrCodeImage), findsNothing);
    expect(find.text(tr.sharingCopyInviteLinkAction), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a project shared through a remote relay opens on its invite", (tester) async {
    await pairWith(Uri.https("relay.example.org"));
    await pumpView(
      tester,
      platformManager: _StubPlatformManager(isDesktop: true),
      isReadOnly: false,
    );
    final tr = Tr.of(tester.element(find.byType(Scaffold).first));

    expect(find.byType(QrCodeImage), findsOneWidget);
    expect(find.text(tr.sharingHostedHereTitle), findsNothing);
    expect(find.byType(Switch), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
