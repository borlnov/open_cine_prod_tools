// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_barcode/act_barcode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The camera view reading a QR code, shared by every screen that scans one, mobile only.
///
/// It asks for the camera permission through ACT's `PermissionsManager` as soon as it is shown: a
/// refusal replaces the camera with a message and a button asking again, which opens the system
/// settings once the system no longer asks. It draws no frame of its own, and fills the square the
/// screen gives it.
class OcptBarcodeScanner extends StatelessWidget {
  /// Called with the raw text of a code the camera read, as often as it reads one.
  final void Function(String scannedText) onScanned;

  /// Class constructor
  const OcptBarcodeScanner({required this.onScanned, super.key});

  /// Build the scanner as a [BarcodeScannerWidget].
  @override
  Widget build(BuildContext context) => BarcodeScannerWidget(
    textGetter: _text,
    frameWidth: 0,
    validator: (barcode) => barcode.rawValue != null,
    onCodeFound: (barcode) => onScanned(barcode.rawValue!),
  );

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
