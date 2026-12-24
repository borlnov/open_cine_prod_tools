// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_exits.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_closer.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_entrance.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// A sheet of the on-set mode over the shot area, on a phone: a scrim over the area, then the sheet
/// on a lighter surface with rounded top corners, a hairline, a shadow and a handle, sliding up.
///
/// The sheet stops just under the banner of the shot when the height allows it, so the banner stays
/// in view under the scrim. It closes by tapping the scrim, by being dragged down from its handle
/// or its header, by the system back and by Escape, each of them the way the cross of its header
/// does; the bottom bar, which is not drawn here, stays usable. A [isShort] sheet (the text) takes
/// the height it wants, up to the one it is given, instead of the whole of it.
///
/// The widget keeps its place in the tree while the sheet it holds changes, so a sheet opened from
/// another keeps the same frame and does not slide again.
class OcptOnSetSheetFrame extends StatefulWidget {
  /// The smallest height a sheet keeps under the banner, in logical pixels; a shorter area lets the
  /// sheet cover the banner.
  static const double minHeight = 320;

  /// The height of the strip holding the handle, in logical pixels.
  static const double handleStrip = 20;

  /// The sheet.
  final Widget child;

  /// Whether the sheet takes the height it wants, up to the one it is given.
  final bool isShort;

  /// The key of the banner of the shot the sheet leaves in view, or null for none.
  final GlobalKey? bannerKey;

  /// Called to close the sheet when its header registered nothing to call.
  final VoidCallback onClosedFallback;

  /// The panel the sheet shows: when it changes, what the previous sheet registered is forgotten.
  final OcptOnSetPanel panel;

  /// Class constructor
  const OcptOnSetSheetFrame({
    super.key,
    required this.child,
    required this.isShort,
    required this.bannerKey,
    required this.onClosedFallback,
    required this.panel,
  });

  /// Create the state holding the closer.
  @override
  State<OcptOnSetSheetFrame> createState() => _OcptOnSetSheetFrameState();
}

/// The state of [OcptOnSetSheetFrame]: the closer its header registers with.
class _OcptOnSetSheetFrameState extends State<OcptOnSetSheetFrame> {
  /// What every way of closing the sheet calls.
  late final OcptSheetCloser _closer = OcptSheetCloser(fallback: () => widget.onClosedFallback());

  /// Forget what the sheet that is gone registered when the panel changes.
  @override
  void didUpdateWidget(OcptOnSetSheetFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panel != widget.panel) {
      _closer.register(null);
    }
  }

  /// Build the scrim and the sheet over it.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(ocptOnSetSheetRadius)),
      side: BorderSide(color: scheme.outline),
    );

    return OcptOnSetSheetExits(
      closer: _closer,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final top = ocptOnSetTopInsetOf(context, widget.bannerKey, constraints.maxHeight);
          final sheet = DecoratedBox(
            decoration: ShapeDecoration(
              shape: shape,
              shadows: const [
                BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, -12)),
              ],
            ),
            child: Material(
              key: const ValueKey('on-set-sheet-surface'),
              color: scheme.onSetSheetFill,
              shape: shape,
              clipBehavior: Clip.antiAlias,
              child: OcptSheetScope(
                closer: _closer,
                child: Column(
                  mainAxisSize: widget.isShort ? MainAxisSize.min : MainAxisSize.max,
                  children: [
                    ListenableBuilder(
                      listenable: _closer,
                      builder: (context, _) => OcptSheetDragZone(
                        child: SizedBox(
                          height: OcptOnSetSheetFrame.handleStrip,
                          width: double.infinity,
                          child: _closer.isLocked
                              ? null
                              : Center(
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
                    ),
                    if (widget.isShort)
                      Flexible(child: widget.child)
                    else
                      Expanded(child: widget.child),
                  ],
                ),
              ),
            ),
          );

          return Stack(
            children: [
              Positioned.fill(
                child: OcptSheetEntrance(
                  child: Semantics(
                    button: true,
                    label: Tr.of(context).onSetSheetCloseTooltip,
                    child: GestureDetector(
                      key: const ValueKey('on-set-sheet-scrim'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _closer.close,
                      child: ColoredBox(color: scheme.onSetScrim),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: top,
                bottom: 0,
                child: OcptSheetEntrance(
                  from: const Offset(0, 1),
                  child: widget.isShort
                      ? Align(alignment: Alignment.bottomCenter, child: sheet)
                      : sheet,
                ),
              ),
            ],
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

/// Get the distance from the top of the area [context] is drawn in to the bottom of the banner
/// [bannerKey] holds, or 0 when there is no banner: where a sheet or a drawer starts under it.
/// The distance is held so that at least [minHeight] is left under the banner.
double ocptOnSetTopInsetOf(
  BuildContext context,
  GlobalKey? bannerKey,
  double areaHeight, {
  double minHeight = OcptOnSetSheetFrame.minHeight,
}) {
  final banner = bannerKey?.currentContext?.findRenderObject();
  final area = context.findRenderObject();
  if (banner is! RenderBox ||
      area is! RenderBox ||
      !banner.attached ||
      !area.attached ||
      !banner.hasSize) {
    return 0;
  }

  final bottom =
      banner.localToGlobal(Offset(0, banner.size.height)).dy - area.localToGlobal(Offset.zero).dy;

  return math.max(0, math.min(bottom, areaHeight - minHeight));
}
