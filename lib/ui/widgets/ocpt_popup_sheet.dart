// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_closer.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_entrance.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// The bottom sheet a popup becomes on a phone: a handle, a header, then the content, as tall as
/// the content up to [maxHeightFactor] of the screen, above the keyboard and the bottom safe area.
///
/// It fills the area it is drawn in and takes taps on the sheet only. Dragging the handle or the
/// header down calls [onClose]. A sheet in an overlay ([isOverlay]) also draws its own scrim,
/// closes on a tap on it and takes the system back; a sheet in a dialog route leaves all three to
/// the route.
class OcptPopupSheet extends StatefulWidget {
  /// The corner radius of the top of the sheet.
  static const double cornerRadius = 16;

  /// The most of the screen's height the sheet takes.
  static const double maxHeightFactor = 0.85;

  /// The height of the strip holding the handle, in logical pixels.
  static const double handleStrip = 20;

  /// The number of sheets drawn in an overlay at the moment.
  static int _openOverlays = 0;

  /// Tell whether a sheet drawn in an overlay is open, which takes the system back first.
  static bool get isOverlayOpen => _openOverlays > 0;

  /// Tell whether [context] is inside a sheet.
  static bool isIn(BuildContext context) =>
      context.findAncestorWidgetOfExactType<OcptPopupSheet>() != null;

  /// The content, which scrolls itself when it may not fit.
  final Widget child;

  /// What is drawn over [child] and dragged like the handle, or null for none.
  final Widget? header;

  /// Called to close the sheet.
  final VoidCallback onClose;

  /// Whether the sheet is drawn in an overlay rather than in a route of its own.
  final bool isOverlay;

  /// Class constructor
  const OcptPopupSheet({
    super.key,
    required this.child,
    required this.onClose,
    this.header,
    this.isOverlay = false,
  });

  /// Create the state holding the closer.
  @override
  State<OcptPopupSheet> createState() => _OcptPopupSheetState();
}

/// The state of [OcptPopupSheet]: the closer its handle and header reach.
class _OcptPopupSheetState extends State<OcptPopupSheet> {
  /// What every way of closing calls.
  late final OcptSheetCloser _closer = OcptSheetCloser(fallback: () => widget.onClose());

  /// Count an overlay sheet in.
  @override
  void initState() {
    super.initState();
    if (widget.isOverlay) {
      OcptPopupSheet._openOverlays++;
    }
  }

  /// Build the sheet, and in an overlay its scrim and its back.
  @override
  Widget build(BuildContext context) {
    if (!widget.isOverlay) {
      return Builder(builder: _buildAnchored);
    }

    // Read from the view: a `Scaffold` above hides the keyboard from what an overlay inherits.
    final content = MediaQuery.fromView(
      view: View.of(context),
      child: Builder(builder: _buildAnchored),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _closer.close();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            key: const ValueKey('popup-sheet-scrim'),
            behavior: HitTestBehavior.opaque,
            onTap: _closer.close,
            child: ColoredBox(color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.5)),
          ),
          content,
        ],
      ),
    );
  }

  /// Build the sheet anchored to the bottom, above the keyboard.
  Widget _buildAnchored(BuildContext context) {
    final media = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;
    final keyboard = media.viewInsets.bottom;
    final maxHeight = math.max(
      0,
      math.min(
        media.size.height * OcptPopupSheet.maxHeightFactor,
        media.size.height - keyboard - media.viewPadding.top,
      ),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(OcptPopupSheet.cornerRadius)),
      side: BorderSide(color: scheme.outlineVariant),
    );
    final header = widget.header;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: OcptSheetEntrance(
          from: const Offset(0, 1),
          child: Material(
            key: const ValueKey('popup-sheet'),
            color: scheme.surfaceContainerHigh,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: OcptSheetScope(
              closer: _closer,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight.toDouble()),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OcptSheetDragZone(
                      child: SizedBox(
                        height: OcptPopupSheet.handleStrip,
                        width: double.infinity,
                        child: Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.outline,
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: const SizedBox(width: 36, height: 4),
                          ),
                        ),
                      ),
                    ),
                    if (header != null) OcptSheetDragZone(child: header),
                    Flexible(child: widget.child),
                    SizedBox(height: media.padding.bottom),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Count the overlay sheet out, and release the closer.
  @override
  void dispose() {
    if (widget.isOverlay) {
      OcptPopupSheet._openOverlays--;
    }
    _closer.dispose();
    super.dispose();
  }
}
