// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_barcode/act_barcode.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_permissions_manager/act_permissions_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:permission_handler/permission_handler.dart' show PermissionStatus;

/// The camera view reading a QR code, shared by every screen that scans one, mobile only.
///
/// It asks for the camera permission through ACT's [PermissionsManager] as soon as it is shown: a
/// refusal replaces the camera with a message and a button asking again, which opens the system
/// settings once the system no longer asks.
///
/// [BarcodeScannerWidget] asks for the permission too, but opens the settings by itself, with no
/// tap, when the camera was already refused for good. So the permission is asked for here first,
/// and that widget is only built once the camera is allowed or the user asked for the settings.
///
/// It draws no frame of its own, and fills the square the screen gives it.
class OcptBarcodeScanner extends StatefulWidget {
  /// Called with the raw text of a code the camera read, as often as it reads one. When several
  /// codes are in view at once, only the first is reported.
  final void Function(String scannedText) onScanned;

  /// Class constructor
  const OcptBarcodeScanner({required this.onScanned, super.key});

  /// Create the [_OcptBarcodeScannerState] holding the state of the scanner.
  @override
  State<OcptBarcodeScanner> createState() => _OcptBarcodeScannerState();
}

/// What the scanner knows of the camera permission.
enum _CameraAccess {
  /// The permission is being read or asked for.
  asking,

  /// The user refused, and the system can still ask.
  refused,

  /// The system no longer asks: only its settings can allow the camera.
  refusedForGood,

  /// The scanner of ACT is shown: the camera is allowed, or the user asked for the settings.
  handedOver,
}

/// The state of [OcptBarcodeScanner].
class _OcptBarcodeScannerState extends State<OcptBarcodeScanner> {
  /// What is known of the camera permission.
  _CameraAccess _access = _CameraAccess.asking;

  /// Whether a code of the capture being handled was already reported.
  bool _hasReportedCapture = false;

  /// Ask for the camera as soon as the scanner is shown.
  @override
  void initState() {
    super.initState();
    unawaited(_askForCamera());
  }

  /// Build the camera view, or the message standing in for it.
  @override
  Widget build(BuildContext context) => switch (_access) {
    _CameraAccess.asking => Center(
      child: Text(Tr.of(context).barcodeScannerWaitingPermission, textAlign: TextAlign.center),
    ),
    _CameraAccess.refused || _CameraAccess.refusedForGood => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(Tr.of(context).barcodeScannerPermissionDenied, textAlign: TextAlign.center),
          TextButton(
            onPressed: _onAskAgainPressed,
            child: Text(Tr.of(context).barcodeScannerAskPermissionAction),
          ),
        ],
      ),
    ),
    _CameraAccess.handedOver => BarcodeScannerWidget(
      textGetter: _text,
      frameWidth: 0,
      validator: (barcode) => barcode.rawValue != null,
      onCodeFound: _onCodeFound,
    ),
  };

  /// Ask for the camera again, or hand over to ACT's scanner, which opens the settings, when the
  /// system had already stopped asking.
  void _onAskAgainPressed() {
    final canOpenSettings = _access == _CameraAccess.refusedForGood;
    setState(() => _access = _CameraAccess.asking);
    unawaited(_askForCamera(canOpenSettings: canOpenSettings));
  }

  /// Ask the system for the camera, which answers at once when it is already allowed or refused for
  /// good. The request also refreshes the status `PermissionsManager` remembers from an earlier
  /// scan, which the settings may have changed since.
  Future<void> _askForCamera({bool canOpenSettings = false}) async {
    final status = await globalGetIt().get<PermissionsManager>().requestPermission(
      PermissionElement.camera,
    );
    if (!mounted) {
      return;
    }

    setState(() {
      _access = switch (status) {
        PermissionStatus.permanentlyDenied || PermissionStatus.restricted =>
          canOpenSettings ? _CameraAccess.handedOver : _CameraAccess.refusedForGood,
        PermissionStatus.denied => _CameraAccess.refused,
        PermissionStatus.granted ||
        PermissionStatus.limited ||
        PermissionStatus.provisional => _CameraAccess.handedOver,
      };
    });
  }

  /// Report the text of [barcode], unless another code of the same capture was.
  ///
  /// The codes of one capture are handed over one after the other in the same turn of the event
  /// loop, so the next microtask is past them all.
  void _onCodeFound(Barcode barcode) {
    if (_hasReportedCapture) {
      return;
    }

    _hasReportedCapture = true;
    scheduleMicrotask(() => _hasReportedCapture = false);
    widget.onScanned(barcode.rawValue!);
  }

  /// Get the translated message of the scanner named by [text].
  static String _text(BuildContext context, BarcodeScannerText text) {
    final tr = Tr.of(context);

    return switch (text) {
      BarcodeScannerText.unsupportedPlatform => tr.barcodeScannerUnsupportedPlatform,
      BarcodeScannerText.waitingPermission => tr.barcodeScannerWaitingPermission,
      BarcodeScannerText.permissionDenied => tr.barcodeScannerPermissionDenied,
      BarcodeScannerText.askPermissionButton => tr.barcodeScannerAskPermissionAction,
      BarcodeScannerText.cameraError => tr.barcodeScannerCameraError,
    };
  }
}
