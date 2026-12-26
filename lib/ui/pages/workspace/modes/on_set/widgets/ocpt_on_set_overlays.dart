// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_exits.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_closer.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_entrance.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// Get the width of the drawer in an area [areaWidth] wide: 60% of it at most, and what leaves the
/// body of the shot [OcptOnSetDrawer.minBodyWidth] beside it, but never under
/// [OcptOnSetDrawer.minWidth].
double ocptOnSetDrawerWidthOf(double areaWidth) => math.max(
  OcptOnSetDrawer.minWidth,
  math.min(areaWidth * OcptOnSetDrawer.widthFactor, areaWidth - OcptOnSetDrawer.minBodyWidth),
);

/// A sheet of the on-set mode drawn as a drawer on the right of the area, under the banner, which
/// keeps the whole width.
///
/// The shot body lives in the width the drawer leaves, so it stays whole and usable beside it: no
/// scrim covers it. The drawer has the surface and the hairline of a sheet, slides in
/// from the right, and closes the way the cross of its header does: by that cross, by the access
/// that opened it, by the system back and by Escape.
class OcptOnSetDrawer extends StatefulWidget {
  /// The share of the width of the area the drawer takes at most.
  static const double widthFactor = 0.6;

  /// The width the body of the shot keeps beside the drawer, in logical pixels.
  static const double minBodyWidth = 328;

  /// The narrowest the drawer gets, in logical pixels.
  static const double minWidth = 260;

  /// The sheet in the drawer.
  final Widget child;

  /// Called to close the drawer when its header registered nothing to call.
  final VoidCallback onClosedFallback;

  /// The key of the head of the shot area, which the drawer starts under, or null for none.
  final GlobalKey? bannerKey;

  /// The panel the drawer shows: when it changes, what the previous sheet registered is forgotten.
  final OcptOnSetPanel panel;

  /// Class constructor
  const OcptOnSetDrawer({
    super.key,
    required this.child,
    required this.onClosedFallback,
    required this.panel,
    this.bannerKey,
  });

  /// Create the state holding the closer.
  @override
  State<OcptOnSetDrawer> createState() => _OcptOnSetDrawerState();
}

/// The state of [OcptOnSetDrawer]: the closer its header registers with.
class _OcptOnSetDrawerState extends State<OcptOnSetDrawer> {
  /// What every way of closing the drawer calls.
  late final OcptSheetCloser _closer = OcptSheetCloser(fallback: () => widget.onClosedFallback());

  /// Forget what the sheet that is gone registered when the panel changes.
  @override
  void didUpdateWidget(OcptOnSetDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panel != widget.panel) {
      _closer.register(null);
    }
  }

  /// Build the drawer on the right of the area, under the banner.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return OcptOnSetSheetExits(
      closer: _closer,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final top = ocptOnSetTopInsetOf(
            context,
            widget.bannerKey,
            constraints.maxHeight,
            minHeight: 200,
          );

          return Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: EdgeInsets.only(top: top),
              child: SizedBox(
                width: ocptOnSetDrawerWidthOf(constraints.maxWidth),
                height: constraints.maxHeight - top,
                child: OcptSheetEntrance(
                  from: const Offset(1, 0),
                  child: Material(
                    key: const ValueKey('on-set-drawer-surface'),
                    color: scheme.onSetSheetFill,
                    shape: Border(left: BorderSide(color: scheme.outline)),
                    clipBehavior: Clip.antiAlias,
                    child: OcptSheetScope(closer: _closer, child: widget.child),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Release the closer.
  @override
  void dispose() {
    _closer.dispose();
    super.dispose();
  }
}

/// A sheet of the on-set mode drawn as a [width] wide window centred over the mode, with a scrim
/// behind it that no touch goes through.
///
/// It is drawn inside the mode and never through a dialog route, so that the mode's own router and
/// blocs stay the ones that open and close it. It has the surface, the hairline and the shadow of a
/// sheet, and rises into place like one.
class OcptOnSetWindow extends StatelessWidget {
  /// The width of the window, in logical pixels.
  static const double width = 480;

  /// The space kept between the window and the edge of the area, in logical pixels.
  static const double margin = 24;

  /// The sheet in the window.
  final Widget child;

  /// Class constructor
  const OcptOnSetWindow({super.key, required this.child});

  /// Build the scrim and the window over it.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ocptOnSetSheetRadius),
      side: BorderSide(color: scheme.outline),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: OcptSheetEntrance(
            child: ModalBarrier(dismissible: false, color: scheme.onSetScrim),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(margin),
            child: SizedBox(
              width: width,
              child: OcptSheetEntrance(
                from: const Offset(0, 0.04),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: shape,
                    shadows: const [
                      BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 12)),
                    ],
                  ),
                  child: Material(
                    color: scheme.onSetSheetFill,
                    shape: shape,
                    clipBehavior: Clip.antiAlias,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
