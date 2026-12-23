// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_exits.dart';

/// The way every gesture that closes a sheet of the on-set mode (the scrim, a drag down, the
/// system back, the Escape key) reaches the sheet's own close button.
///
/// The header of the sheet on show registers what its cross does, so that every way of closing does
/// exactly that, with whatever it must flush before: nothing typed in a sheet is lost by a gesture
/// the cross would have kept it from losing. A sheet that has no way out but its own answers locks
/// the closer, and no gesture closes it then. The frame forgets what was registered whenever the
/// sheet it holds changes, so a callback of a sheet that is gone never runs.
class OcptOnSetSheetCloser extends ChangeNotifier {
  /// What closes the sheet when nothing is registered.
  final VoidCallback fallback;

  /// What a drag on the handle of the frame does for a sheet that resizes with it, or null for a
  /// sheet that only closes.
  OcptOnSetSheetDrag? drag;

  /// What the cross of the header of the sheet on show does, or null while none registered.
  VoidCallback? _onClosed;

  /// Whether the sheet on show has no way out.
  bool _isLocked = false;

  /// Tell whether the sheet on show has no way out but its own answers.
  bool get isLocked => _isLocked;

  /// Class constructor
  OcptOnSetSheetCloser({required this.fallback});

  /// Register [onClosed] as what the cross of the sheet on show does, which unlocks the closer and
  /// forgets the drag of the previous sheet, or null to forget what was registered.
  void register(VoidCallback? onClosed) {
    _onClosed = onClosed;
    drag = null;
    _setLocked(false);
  }

  /// Lock the closer: the sheet on show has no way out, and no gesture closes it.
  void lock() {
    _onClosed = null;
    drag = null;
    _setLocked(true);
  }

  /// Hold [value] as the lock, and tell the listeners once the frame is built.
  void _setLocked(bool value) {
    if (_isLocked == value) {
      return;
    }

    _isLocked = value;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (hasListeners) {
        notifyListeners();
      }
    });
  }

  /// Close the sheet the way its cross does, or do nothing while the closer is locked.
  void close() {
    if (_isLocked) {
      return;
    }

    (_onClosed ?? fallback)();
  }
}

/// What a drag on the handle of the frame does for a sheet that is resized by it: it follows the
/// finger, and decides what to do when the finger leaves.
class OcptOnSetSheetDrag {
  /// Called with each step of the finger, down being positive.
  final ValueChanged<double> onUpdated;

  /// Called when the finger leaves, with the distance dragged down in all and the speed.
  final void Function(double dragged, double velocity) onEnded;

  /// Class constructor
  const OcptOnSetSheetDrag({required this.onUpdated, required this.onEnded});
}

/// The [OcptOnSetSheetCloser] of the sheet a widget is drawn in.
class OcptOnSetSheetScope extends InheritedWidget {
  /// The closer of the sheet.
  final OcptOnSetSheetCloser closer;

  /// Class constructor
  const OcptOnSetSheetScope({super.key, required this.closer, required super.child});

  /// Tell whether the closer changed.
  @override
  bool updateShouldNotify(OcptOnSetSheetScope oldWidget) => closer != oldWidget.closer;

  /// Get the closer of the sheet [context] is drawn in, or null when it is in none.
  static OcptOnSetSheetCloser? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OcptOnSetSheetScope>()?.closer;
}

/// A zone of a sheet that closes it when dragged down far or fast enough: its handle and its
/// header, never its list, so that scrolling a list never closes the sheet.
class OcptOnSetSheetDragZone extends StatefulWidget {
  /// The distance dragged down that closes the sheet, in logical pixels.
  static const double closeDistance = 56;

  /// The speed of a downward fling that closes the sheet, in logical pixels per second.
  static const double closeVelocity = 700;

  /// What the zone holds.
  final Widget child;

  /// Class constructor
  const OcptOnSetSheetDragZone({super.key, required this.child});

  /// Create the state holding the distance dragged so far.
  @override
  State<OcptOnSetSheetDragZone> createState() => _OcptOnSetSheetDragZoneState();
}

/// The state of [OcptOnSetSheetDragZone]: how far the finger went down.
class _OcptOnSetSheetDragZoneState extends State<OcptOnSetSheetDragZone> {
  /// How far the finger went down, in logical pixels.
  double _dragged = 0;

  /// Build the zone as a [GestureDetector] over its child.
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (_) => _dragged = 0,
    onVerticalDragUpdate: (details) {
      _dragged += details.delta.dy;
      OcptOnSetSheetScope.maybeOf(context)?.drag?.onUpdated(details.delta.dy);
    },
    onVerticalDragEnd: (details) {
      final closer = OcptOnSetSheetScope.maybeOf(context);
      final drag = closer?.drag;
      if (drag != null) {
        drag.onEnded(_dragged, details.velocity.pixelsPerSecond.dy);
      } else if (_dragged >= OcptOnSetSheetDragZone.closeDistance ||
          details.velocity.pixelsPerSecond.dy >= OcptOnSetSheetDragZone.closeVelocity) {
        closer?.close();
      }
      _dragged = 0;
    },
    child: widget.child,
  );
}

/// A widget that plays a short entrance once, when it first appears: a slide from [from] (a share
/// of its own size) and a fade. It plays nothing when the platform asks for reduced motion, and
/// nothing again when what it holds changes, so a sheet opened from another keeps its frame still.
class OcptOnSetEntrance extends StatefulWidget {
  /// How long the entrance lasts.
  static const Duration duration = Duration(milliseconds: 220);

  /// What enters.
  final Widget child;

  /// Where the child starts from, as a share of its own size.
  final Offset from;

  /// Class constructor
  const OcptOnSetEntrance({super.key, required this.child, this.from = Offset.zero});

  /// Create the state holding the animation.
  @override
  State<OcptOnSetEntrance> createState() => _OcptOnSetEntranceState();
}

/// The state of [OcptOnSetEntrance]: the animation, started once.
class _OcptOnSetEntranceState extends State<OcptOnSetEntrance> with SingleTickerProviderStateMixin {
  /// The animation of the entrance.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: OcptOnSetEntrance.duration,
  );

  /// The curve of the entrance.
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  /// Whether the animation was started already.
  bool _isStarted = false;

  /// Start the animation the first time the dependencies are known, unless motion is reduced.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) {
      return;
    }

    _isStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  /// Build the child under a fade and a slide.
  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: Tween<Offset>(begin: widget.from, end: Offset.zero).animate(_curve),
      child: widget.child,
    ),
  );

  /// Release the animation.
  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }
}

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
  late final OcptOnSetSheetCloser _closer = OcptOnSetSheetCloser(
    fallback: () => widget.onClosedFallback(),
  );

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
              child: OcptOnSetSheetScope(
                closer: _closer,
                child: Column(
                  mainAxisSize: widget.isShort ? MainAxisSize.min : MainAxisSize.max,
                  children: [
                    ListenableBuilder(
                      listenable: _closer,
                      builder: (context, _) => OcptOnSetSheetDragZone(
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
                child: OcptOnSetEntrance(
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
                child: OcptOnSetEntrance(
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
