// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';

/// The height under which a budget view keeping a foot in place scrolls rather than squeezing it,
/// on a phone, in logical pixels.
const double _ocptBudgetViewMinHeight = 520;

/// The budget view shown, with [clearance] of scrollable room after it and, on a phone, at least as
/// tall as its fixed parts need when it keeps a foot in place.
///
/// A view takes the whole height it is given, as it does on a wider window, and nothing is taken
/// from it: scrolling on brings what it keeps in place at its foot above the floating add button.
/// Flutter leaves a drag to the innermost list, even at its end, so on a phone what a list cannot
/// take, a drag or a fling, is passed to the scrollable around it: one gesture reaches both ends of
/// the view. The tree is the same at every width, so that the view keeps its state when a phone is
/// turned.
class OcptBudgetViewScroller extends StatefulWidget {
  /// The room left to scroll after the view.
  final double clearance;

  /// Whether the view keeps a foot in place under a list, rather than scrolling as a whole.
  final bool keepsFoot;

  /// The view.
  final Widget child;

  /// Class constructor
  const OcptBudgetViewScroller({
    super.key,
    required this.clearance,
    required this.keepsFoot,
    required this.child,
  });

  /// Create the [_OcptBudgetViewScrollerState] holding the controller of the view.
  @override
  State<OcptBudgetViewScroller> createState() => _OcptBudgetViewScrollerState();
}

/// The state of [OcptBudgetViewScroller].
class _OcptBudgetViewScrollerState extends State<OcptBudgetViewScroller> {
  /// The controller of the scrolling of the whole view.
  final ScrollController _controller = ScrollController();

  /// Build the view inside a [SingleChildScrollView].
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isPhone = ocptIsPhoneWidth(MediaQuery.sizeOf(context).width);
      final height = isPhone && widget.keepsFoot
          ? math.max(constraints.maxHeight, _ocptBudgetViewMinHeight)
          : constraints.maxHeight;
      final behavior = ScrollConfiguration.of(context);

      return SingleChildScrollView(
        controller: _controller,
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.clearance),
          child: SizedBox(
            height: height,
            child: NotificationListener<ScrollNotification>(
              onNotification: _passOn,
              child: ScrollConfiguration(
                // A list bouncing past its end would report nothing to pass on.
                behavior: isPhone
                    ? behavior.copyWith(physics: const ClampingScrollPhysics())
                    : behavior,
                child: widget.child,
              ),
            ),
          ),
        ),
      );
    },
  );

  /// Pass what a vertical list of the view could not take to the first scrollable around it which
  /// can: the rest of a drag, or the speed of a fling.
  bool _passOn(ScrollNotification notification) {
    final source = notification.context;
    if (notification.metrics.axis != Axis.vertical ||
        source == null ||
        !ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)) {
      return false;
    }

    if (notification is OverscrollNotification) {
      final isDrag = notification.dragDetails != null;
      final way = isDrag ? notification.overscroll : notification.velocity;
      final position = _roomAround(source, way);
      if (isDrag) {
        position?.jumpTo(
          (position.pixels + notification.overscroll).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      } else {
        position?.goBallistic(notification.velocity);
      }
    } else if (notification is ScrollEndNotification) {
      // A finger lifted while the list is already at its end starts no fling of the list's own.
      final speed = -(notification.dragDetails?.primaryVelocity ?? 0);
      final metrics = notification.metrics;
      if ((speed > 0 && metrics.extentAfter == 0) || (speed < 0 && metrics.extentBefore == 0)) {
        _roomAround(source, speed)?.goBallistic(speed);
      }
    }

    return false;
  }

  /// Get the first scrollable around the list of [source] with room left towards [way], the view's
  /// own being the last one looked at, or null when none has any.
  ScrollPositionWithSingleContext? _roomAround(BuildContext source, double way) {
    var scrollable = Scrollable.maybeOf(source, axis: Axis.vertical);
    while (scrollable != null && _controller.hasClients) {
      if (identical(scrollable.position, _controller.position)) {
        return null;
      }

      scrollable = Scrollable.maybeOf(scrollable.context, axis: Axis.vertical);
      final position = scrollable?.position;
      if (position is ScrollPositionWithSingleContext &&
          (way > 0 ? position.extentAfter > 0 : position.extentBefore > 0)) {
        return position;
      }
    }

    return null;
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
