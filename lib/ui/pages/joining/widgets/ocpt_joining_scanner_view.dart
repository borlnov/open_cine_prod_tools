// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/widgets/ocpt_joining_scan_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/widgets/ocpt_joining_scan_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_barcode_scanner.dart';

/// The Rejoindre screen's camera-scan tab, mobile only — the camera is instantiated **only**
/// while this widget is actually mounted, which the page itself gates on
/// `PlatformManager.isMobile`: a desktop build never reaches this widget at all. The camera
/// permission is [OcptBarcodeScanner]'s own concern.
///
/// [status] paints [OcptJoiningScanFrame]'s own border around the camera preview — driven by the
/// page off `OcptJoiningBloc`'s state, not by this widget, which has no opinion of its own on
/// whether a scan led anywhere.
class OcptJoiningScannerView extends StatefulWidget {
  /// Called with the raw text a scanned QR code decoded to — not necessarily a valid invite, which
  /// the bloc is the one to decide.
  final void Function(String scannedText) onScanned;

  /// The frame's own current status — see [OcptJoiningScanFrame].
  final OcptJoiningScanStatus status;

  /// Class constructor
  const OcptJoiningScannerView({required this.onScanned, required this.status, super.key});

  /// Create the [_OcptJoiningScannerViewState] holding the state of the joining scanner view.
  @override
  State<OcptJoiningScannerView> createState() => _OcptJoiningScannerViewState();
}

/// The state of [OcptJoiningScannerView].
class _OcptJoiningScannerViewState extends State<OcptJoiningScannerView> {
  /// The raw value of the last code reported through [OcptJoiningScannerView.onScanned], or null
  /// before any has been. A code can be read again for as long as it stays framed, so it is only
  /// reported when it differs from this — which is also what lets the camera re-arm for a fresh
  /// attempt after an invalid code: nothing has to be reset by hand, framing a *different* code is
  /// enough to report it.
  String? _lastReportedValue;

  /// Build the joining scanner view as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: OcptJoiningScanFrame(
                status: widget.status,
                child: OcptBarcodeScanner(onScanned: _onScanned),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr.joiningScannerHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  /// Report a newly read code to [OcptJoiningScannerView.onScanned], ignoring a repeat of
  /// [_lastReportedValue] — see that field's own doc comment for why this is also what re-arms the
  /// camera for a fresh attempt.
  void _onScanned(String scannedText) {
    if (scannedText == _lastReportedValue) {
      return;
    }

    _lastReportedValue = scannedText;
    widget.onScanned(scannedText);
  }
}
