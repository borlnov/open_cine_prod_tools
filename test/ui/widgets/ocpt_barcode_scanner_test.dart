// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_permissions_manager/act_permissions_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_enrolment.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/widgets/ocpt_joining_scan_status.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/widgets/ocpt_joining_scanner_view.dart';
import 'package:open_cine_prod_tools/ui/pages/repointing/widgets/ocpt_repointing_configure_view.dart';
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

/// An Android device.
class _AndroidPlatformManager extends PlatformManager {
  /// Tell that the device runs Android.
  @override
  bool get isAndroid => true;

  /// Tell that the device doesn't run iOS.
  @override
  bool get isIos => false;

  /// Tell that the device doesn't run Linux.
  @override
  bool get isLinux => false;

  /// Tell that the device doesn't run Windows.
  @override
  bool get isWindows => false;

  /// Tell that the device doesn't run Fuchsia.
  @override
  bool get isFuchsia => false;

  /// Get the version of Android.
  @override
  int? get version => 34;
}

/// An application which is never left.
class _StillAppLifeCycleManager extends AppLifeCycleManager {
  /// Emit nothing.
  @override
  Stream<AppLifecycleState?> get lifeCycleStream => const Stream.empty();
}

/// A device whose camera permission answers [answer] when it is asked.
class _PermissionsPlatform extends PermissionHandlerPlatform {
  /// The status the permission takes once requested.
  PermissionStatus answer = PermissionStatus.granted;

  /// The status of the permission.
  PermissionStatus status = PermissionStatus.denied;

  /// How many times the settings of the application were opened.
  int openedSettings = 0;

  /// How many times the permission was asked of the user.
  int requests = 0;

  /// Get the status of the permission.
  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async => status;

  /// Request the permissions, which take [answer].
  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(List<Permission> permissions) async {
    requests++;
    status = answer;
    return {for (final permission in permissions) permission: answer};
  }

  /// Count the opening of the settings.
  @override
  Future<bool> openAppSettings() async {
    openedSettings++;
    return true;
  }
}

/// A camera drawing nothing, which reads what the test gives it.
class _ScannerPlatform extends MobileScannerPlatform {
  /// The captures sent to the scanner.
  final StreamController<BarcodeCapture?> captures = StreamController.broadcast();

  /// Get the captures.
  @override
  Stream<BarcodeCapture?> get barcodesStream => captures.stream;

  /// Emit nothing.
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  /// Emit nothing.
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  /// Build an empty view.
  @override
  Widget buildCameraView() => const SizedBox.shrink();

  /// Start at once.
  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async =>
      const MobileScannerViewAttributes(
        cameraDirection: CameraFacing.back,
        currentTorchMode: TorchState.off,
        size: Size(640, 480),
      );

  /// Do nothing.
  @override
  Future<void> stop() async {}

  /// Do nothing.
  @override
  Future<void> pause() async {}

  /// Read the codes [rawValues], all in view at once.
  void read(List<String> rawValues) => captures.add(
    BarcodeCapture(barcodes: [for (final rawValue in rawValues) Barcode(rawValue: rawValue)]),
  );

  /// Do nothing.
  @override
  Future<void> dispose() async {}
}

/// Run the tests of the QR scanner, as the joining screen shows it.
void main() {
  late FakeGlobalManager globalManager;
  late _PermissionsPlatform permissions;
  late _ScannerPlatform camera;
  late List<String> scanned;

  setUp(() async {
    globalManager = FakeGlobalManager.install();
    permissions = _PermissionsPlatform();
    PermissionHandlerPlatform.instance = permissions;
    camera = _ScannerPlatform();
    MobileScannerPlatform.instance = camera;
    MobileScannerController.resetPlatformSessionOwner();
    scanned = [];

    final lifeCycleManager = _StillAppLifeCycleManager();
    await lifeCycleManager.initLifeCycle();
    final permissionsManager = PermissionsManager();
    await permissionsManager.initLifeCycle();
    globalGetIt()
      ..registerSingleton<PlatformManager>(_AndroidPlatformManager())
      ..registerSingleton<AppLifeCycleManager>(lifeCycleManager)
      ..registerSingleton<PermissionsManager>(permissionsManager);
  });

  tearDown(() async => globalManager.reset());

  /// Let the permission be read and the camera start.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    // A refused permission is read again for a while, 300 ms at a time
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// Show the scanner tab, and wait for the camera unless [isSettled] is false.
  Future<void> pumpScanner(WidgetTester tester, {bool isSettled = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: OcptJoiningScannerView(
              status: OcptJoiningScanStatus.idle,
              onScanned: scanned.add,
            ),
          ),
        ),
      ),
    );
    if (isSettled) {
      await settle(tester);
    }
  }

  testWidgets("a refused camera shows why, and a button asking again", (tester) async {
    permissions.answer = PermissionStatus.denied;
    await pumpScanner(tester);
    final tr = Tr.of(tester.element(find.byType(Scaffold)));

    expect(find.text(tr.barcodeScannerPermissionDenied), findsOneWidget);
    expect(find.text(tr.barcodeScannerAskPermissionAction), findsOneWidget);
    expect(find.byType(MobileScanner), findsNothing);

    permissions.answer = PermissionStatus.granted;
    await tester.tap(find.text(tr.barcodeScannerAskPermissionAction));
    await settle(tester);

    expect(find.byType(MobileScanner), findsOneWidget);
    expect(find.text(tr.barcodeScannerPermissionDenied), findsNothing);
  });

  testWidgets("a code kept in front of the camera is reported once", (tester) async {
    await pumpScanner(tester);

    for (final code in ["first", "first", "second"]) {
      camera.read([code]);
      await tester.pump();
      await tester.pump();
    }

    expect(scanned, ["first", "second"]);
  });

  testWidgets("only the first of the codes in view is reported", (tester) async {
    await pumpScanner(tester);

    for (var i = 0; i < 2; i++) {
      camera.read(["invite", "product"]);
      await tester.pump();
      await tester.pump();
    }

    expect(scanned, ["invite"]);
  });

  testWidgets("a camera refused for good opens the settings from the button only", (tester) async {
    permissions
      ..status = PermissionStatus.permanentlyDenied
      ..answer = PermissionStatus.permanentlyDenied;
    await pumpScanner(tester);
    final tr = Tr.of(tester.element(find.byType(Scaffold)));

    expect(find.text(tr.barcodeScannerPermissionDenied), findsOneWidget);
    expect(permissions.openedSettings, 0);

    await tester.tap(find.text(tr.barcodeScannerAskPermissionAction));
    await settle(tester);

    expect(permissions.openedSettings, 1);
    // The wait for the answer of the settings gives up by itself
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets("a second refusal does not open the settings", (tester) async {
    permissions.answer = PermissionStatus.denied;
    await pumpScanner(tester);
    final tr = Tr.of(tester.element(find.byType(Scaffold)));

    permissions.answer = PermissionStatus.permanentlyDenied;
    await tester.tap(find.text(tr.barcodeScannerAskPermissionAction));
    await settle(tester);

    expect(permissions.openedSettings, 0);
    expect(find.text(tr.barcodeScannerPermissionDenied), findsOneWidget);
  });

  testWidgets("a camera allowed in the settings meanwhile starts at once", (tester) async {
    permissions.answer = PermissionStatus.permanentlyDenied;
    await pumpScanner(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    permissions.status = PermissionStatus.granted;
    await pumpScanner(tester);

    expect(find.byType(MobileScanner), findsOneWidget);
    expect(permissions.openedSettings, 0);
    expect(permissions.requests, 1);
  });

  testWidgets("leaving while the camera is being asked for raises nothing", (tester) async {
    permissions.answer = PermissionStatus.denied;
    await pumpScanner(tester, isSettled: false);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));

    expect(tester.takeException(), isNull);
  });

  testWidgets("switching relay scans again after a code which is not a relay", (tester) async {
    final requested = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Scaffold(
          body: OcptRepointingConfigureView(
            isRepointing: false,
            onRepointRequested: (relayBaseUri, _) => requested.add(relayBaseUri),
          ),
        ),
      ),
    );
    await settle(tester);
    final scanButton = find.text(
      Tr.of(tester.element(find.byType(Scaffold))).repointingScanQrAction,
    );
    await tester.ensureVisible(scanButton);
    await tester.tap(scanButton);
    await settle(tester);

    camera.read(["not a relay"]);
    await settle(tester);
    expect(requested, isEmpty);
    expect(find.byType(MobileScanner), findsOneWidget);

    final relayBaseUri = Uri.parse("https://relay.example.org/");
    final enrolment = OcptRelayEnrolment(relayBaseUri: relayBaseUri, enrolmentSecret: "secret");
    camera.read([enrolment.toEnrolmentString()]);
    await settle(tester);
    expect(requested, [relayBaseUri]);
  });
}
