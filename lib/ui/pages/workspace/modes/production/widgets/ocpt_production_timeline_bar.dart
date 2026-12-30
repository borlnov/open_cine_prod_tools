// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_drag_handle.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar_style.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_shapes.dart';

/// What holds a bar: the gesture on its body, or one of its touch handles.
enum _BarGesture { bar, startHandle, deadlineHandle }

/// The bar of one task, or the diamond of one milestone, on the production's timeline, with the
/// gestures and keys that move it. It fills its row.
///
/// With a mouse, dragging the bar moves it and dragging an edge resizes it. With a finger or a pen,
/// a swipe scrolls and a long press then a drag moves. The selected bar has a round knob at each
/// end, which a finger or a mouse drags to resize it, taking the pointer at once. What is held is
/// drawn see-through and raised.
/// Focused and selected, the left and right arrows move it by a day, and with Shift move the
/// deadline. A click or a tap selects it.
class OcptProductionTimelineBar extends StatefulWidget {
  /// The devices a plain drag scrolls with, which move a bar after a long press instead.
  static const Set<PointerDeviceKind> _touchDevices = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  /// The id of the task or of the milestone.
  final String rowId;

  /// Whether the row is a milestone, drawn as a diamond and never resized.
  final bool isMilestone;

  /// The axis the bar is placed on.
  final OcptProductionScale scale;

  /// The days the bar shows.
  final OcptTaskDates dates;

  /// How the bar is painted, or null for a diamond.
  final OcptProductionTimelineBarStyle? style;

  /// What a screen reader says of it.
  final String semanticsLabel;

  /// The dates shown beside the bar while it is dragged, or null.
  final String? dragLabel;

  /// Whether the row is the selected one.
  final bool isSelected;

  /// Whether the row can be moved: false under a read-only preview.
  final bool isEditable;

  /// The height of the row.
  final double rowHeight;

  /// The horizontal scroll of the timeline.
  final ScrollController horizontal;

  /// The width of the part of the timeline on screen.
  final double viewport;

  /// Called to select the row.
  final VoidCallback onSelected;

  /// Class constructor
  const OcptProductionTimelineBar({
    super.key,
    required this.rowId,
    required this.isMilestone,
    required this.scale,
    required this.dates,
    required this.style,
    required this.semanticsLabel,
    required this.dragLabel,
    required this.isSelected,
    required this.isEditable,
    required this.rowHeight,
    required this.horizontal,
    required this.viewport,
    required this.onSelected,
  });

  /// Create the [_OcptProductionTimelineBarState] holding the gesture of the bar.
  @override
  State<OcptProductionTimelineBar> createState() => _OcptProductionTimelineBarState();
}

/// The state of [OcptProductionTimelineBar]: its focus and where the pointer took it.
class _OcptProductionTimelineBarState extends State<OcptProductionTimelineBar>
    with AutomaticKeepAliveClientMixin {
  /// The side of a milestone's diamond.
  static const double _diamondSize = 13;

  /// The width of the zone of an edge a mouse drags, outside the bar.
  static const double _mouseEdgeOutside = 3;

  /// The width of the zone of an edge a mouse drags, inside the bar.
  static const double _mouseEdgeInside = 6;

  /// The width of the zone of an edge of a narrow bar, all of it outside.
  static const double _narrowEdge = 6;

  /// The width under which a bar is too narrow to hold both edges and a middle that moves it.
  static const double _narrowBarWidth = 3 * _mouseEdgeInside;

  /// The width of the touch target of a knob.
  static const double _knobTarget = 40;

  /// The part of the target of a knob that lies on the bar.
  static const double _knobTargetInside = 8;

  /// The space between a bar too short and the knobs that stay outside it.
  static const double _knobGap = 1;

  /// The width under which the targets of the knobs stay off the bar, to leave it a middle.
  static const double _knobsOutsideWidth = 40;

  /// The opacity of what is held.
  static const double _heldOpacity = 0.6;

  /// The focus of the bar, for the keyboard.
  final FocusNode _focusNode = FocusNode(debugLabel: "production timeline bar");

  /// The bloc the gestures are reported to.
  late final OcptProductionTimelineBloc _timelineBloc;

  /// The gesture holding the bar, or null.
  _BarGesture? _gesture;

  /// The day the gesture is measured from, whose place follows the axis.
  DateTime _anchorDay = DateTime(0);

  /// Where the pointer took the bar, counted from the place of [_anchorDay].
  double _anchorX = 0;

  /// The number of days the gesture is at.
  int _days = 0;

  /// The furthest the pointer went from where it took the bar.
  double _travel = 0;

  /// Keep the bar alive while it is held or focused, so that scrolling it away loses neither.
  @override
  bool get wantKeepAlive => _gesture != null || _focusNode.hasFocus;

  /// Get the width of the bar.
  double get _barWidth => widget.isMilestone
      ? _diamondSize
      : (ocptDaysBetween(widget.dates.start, widget.dates.deadline) + 1) * widget.scale.dayWidth;

  /// Get the place of the left edge of the bar.
  double get _barLeft => widget.isMilestone
      ? widget.scale.xOf(widget.dates.start) + widget.scale.dayWidth / 2 - _diamondSize / 2
      : widget.scale.xOf(widget.dates.start);

  /// Read the bloc and follow the focus.
  @override
  void initState() {
    super.initState();
    _timelineBloc = context.read<OcptProductionTimelineBloc>();
    _focusNode.addListener(_onFocusChanged);
  }

  /// Build the bar as a [Stack] over its row.
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final left = _barLeft;
    final width = _barWidth;
    final isNarrowBar = !widget.isMilestone && width < _narrowBarWidth;
    final outside = widget.isMilestone ? 10.0 : (isNarrowBar ? _narrowEdge : _mouseEdgeOutside);
    final boxWidth = width + 2 * outside;
    // The whole body of a narrow bar moves it.
    final edge = isNarrowBar ? outside : outside + _mouseEdgeInside;
    final barHeight = widget.rowHeight * 0.6;
    final hasHandles = widget.isSelected && widget.isEditable && !widget.isMilestone;
    final dragLabel = widget.dragLabel;
    // The dates show beside a bar exactly while it is held.
    final isHeld = dragLabel != null;
    final knobsInside = width < _knobsOutsideWidth ? 0.0 : _knobTargetInside;
    // Where the knob is, counted from the end of the bar towards the outside.
    final knobOutside = width < _knobsOutsideWidth
        ? OcptProductionTimelineKnob.size / 2 + _knobGap
        : 0.0;
    // Before the bar when it would leave the screen after it.
    final offset = widget.horizontal.hasClients ? widget.horizontal.offset : 0.0;
    // The room the dates take, which a year or a larger text makes longer.
    final labelRoom = math.max(
      170,
      MediaQuery.textScalerOf(context).scale((dragLabel?.length ?? 0) * 7) + 28,
    );
    final isLabelBefore = left + width + labelRoom > offset + widget.viewport;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          key: const ValueKey("bar"),
          left: left - outside,
          width: boxWidth,
          top: 0,
          bottom: 0,
          child: Focus(
            focusNode: _focusNode,
            onKeyEvent: _onKey,
            child: Semantics(
              button: true,
              selected: widget.isSelected,
              label: widget.semanticsLabel,
              onTap: widget.onSelected,
              excludeSemantics: true,
              child: Listener(
                onPointerCancel: (_) => _cancel(_BarGesture.bar),
                child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: _barGestures(
                    boxWidth,
                    edge,
                    MediaQuery.maybeGestureSettingsOf(context),
                  ),
                  child: MouseRegion(
                    cursor: !widget.isEditable
                        ? SystemMouseCursors.click
                        : (_gesture == null
                              ? SystemMouseCursors.grab
                              : SystemMouseCursors.grabbing),
                    child: Stack(
                      children: [
                        Positioned(
                          left: outside,
                          width: width,
                          top: (widget.rowHeight - (widget.isMilestone ? width : barHeight)) / 2,
                          height: widget.isMilestone ? width : barHeight,
                          child: Opacity(
                            opacity: isHeld ? _heldOpacity : 1,
                            child: widget.isMilestone
                                ? OcptProductionTimelineDiamond(
                                    isHighlighted: _focusNode.hasFocus,
                                    isHeld: isHeld,
                                  )
                                : OcptProductionTimelineBarShape(
                                    style: widget.style!,
                                    isHighlighted: _focusNode.hasFocus || widget.isSelected,
                                    isHeld: isHeld,
                                  ),
                          ),
                        ),
                        if (widget.isEditable && !widget.isMilestone) ...[
                          Positioned(
                            left: 0,
                            width: edge,
                            top: 0,
                            bottom: 0,
                            child: const MouseRegion(cursor: SystemMouseCursors.resizeLeftRight),
                          ),
                          Positioned(
                            right: 0,
                            width: edge,
                            top: 0,
                            bottom: 0,
                            child: const MouseRegion(cursor: SystemMouseCursors.resizeLeftRight),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (hasHandles) ...[
          Positioned(
            key: const ValueKey("start-handle"),
            left: left - _knobTarget + knobsInside,
            width: _knobTarget,
            top: 0,
            bottom: 0,
            child: _KnobHandle(
              centre: _knobTarget - knobsInside - knobOutside,
              onStarted: (position) =>
                  _begin(_BarGesture.startHandle, position, OcptProductionDragHandle.start),
              onMoved: (position) => _move(_BarGesture.startHandle, position),
              onDropped: () => _drop(_BarGesture.startHandle),
              onCancelled: () => _cancel(_BarGesture.startHandle),
            ),
          ),
          Positioned(
            key: const ValueKey("deadline-handle"),
            left: left + width - knobsInside,
            width: _knobTarget,
            top: 0,
            bottom: 0,
            child: _KnobHandle(
              centre: knobsInside + knobOutside,
              onStarted: (position) =>
                  _begin(_BarGesture.deadlineHandle, position, OcptProductionDragHandle.deadline),
              onMoved: (position) => _move(_BarGesture.deadlineHandle, position),
              onDropped: () => _drop(_BarGesture.deadlineHandle),
              onCancelled: () => _cancel(_BarGesture.deadlineHandle),
            ),
          ),
        ],
        if (dragLabel != null)
          Positioned(
            left: isLabelBefore ? null : left + width + 12,
            right: isLabelBefore ? widget.scale.width - left + 12 : null,
            top: 0,
            bottom: 0,
            child: _DragLabel(label: dragLabel),
          ),
      ],
    );
  }

  /// Get the gestures of the bar, [boxWidth] wide with its edges [edge] wide.
  Map<Type, GestureRecognizerFactory> _barGestures(
    double boxWidth,
    double edge,
    DeviceGestureSettings? settings,
  ) => {
    TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
      TapGestureRecognizer.new,
      (recognizer) => recognizer
        ..gestureSettings = settings
        ..onTap = _select,
    ),
    if (widget.isEditable) ...{
      HorizontalDragGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
            () => HorizontalDragGestureRecognizer(supportedDevices: {PointerDeviceKind.mouse}),
            (recognizer) => recognizer
              ..gestureSettings = settings
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = (details) {
                final x = details.localPosition.dx;
                _begin(
                  _BarGesture.bar,
                  details.globalPosition,
                  widget.isMilestone || (x >= edge && x <= boxWidth - edge)
                      ? OcptProductionDragHandle.move
                      : (x < edge
                            ? OcptProductionDragHandle.start
                            : OcptProductionDragHandle.deadline),
                );
              }
              ..onUpdate = ((details) => _move(_BarGesture.bar, details.globalPosition))
              ..onEnd = ((_) => _drop(_BarGesture.bar))
              ..onCancel = () => _cancel(_BarGesture.bar),
          ),
      LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
        () => LongPressGestureRecognizer(supportedDevices: OcptProductionTimelineBar._touchDevices),
        (recognizer) => recognizer
          ..gestureSettings = settings
          ..onLongPressStart = (details) {
            unawaited(HapticFeedback.selectionClick());
            _begin(_BarGesture.bar, details.globalPosition, OcptProductionDragHandle.move);
          }
          ..onLongPressMoveUpdate = ((details) => _move(_BarGesture.bar, details.globalPosition))
          ..onLongPressEnd = ((_) => _drop(_BarGesture.bar))
          ..onLongPressCancel = () => _cancel(_BarGesture.bar),
      ),
    },
  };

  /// Take the focus and select the row.
  void _select() {
    _focusNode.requestFocus();
    widget.onSelected();
  }

  /// Take hold of the bar by [handle] with [gesture], the pointer being at [global], unless a
  /// row is held already.
  void _begin(_BarGesture gesture, Offset global, OcptProductionDragHandle handle) {
    if (_gesture != null || _timelineBloc.state.drag != null) {
      return;
    }

    _gesture = gesture;
    _anchorDay = widget.dates.start;
    _anchorX = _contentX(global);
    _days = 0;
    _travel = 0;
    updateKeepAlive();
    _timelineBloc.add(
      OcptProductionDragStartedEvent(
        rowId: widget.rowId,
        isMilestone: widget.isMilestone,
        handle: handle,
      ),
    );
  }

  /// Get where [global] is on the timeline, counted from the place of the anchor day, so that
  /// neither a scroll nor a longer axis moves what is held.
  double _contentX(Offset global) =>
      global.dx + widget.horizontal.offset - widget.scale.xOf(_anchorDay);

  /// Follow the pointer of [gesture] to [global].
  void _move(_BarGesture gesture, Offset global) {
    if (_gesture != gesture) {
      return;
    }

    final distance = _contentX(global) - _anchorX;
    _travel = math.max(_travel, distance.abs());
    final days = (distance / widget.scale.dayWidth).round();
    if (days != _days) {
      _days = days;
      _timelineBloc.add(OcptProductionDragMovedEvent(rowId: widget.rowId, days: days));
    }
  }

  /// Let go of the bar held by [gesture]. A click whose pointer shook is still a click.
  void _drop(_BarGesture gesture) {
    if (_gesture != gesture) {
      return;
    }

    _gesture = null;
    updateKeepAlive();
    _timelineBloc.add(OcptProductionDragDroppedEvent(rowId: widget.rowId));
    if (_days == 0 && _travel < 4) {
      _select();
    }
  }

  /// Give up [gesture], if it holds the bar.
  void _cancel(_BarGesture gesture) {
    if (_gesture != gesture) {
      return;
    }

    _gesture = null;
    updateKeepAlive();
    _timelineBloc.add(OcptProductionDragCancelledEvent(rowId: widget.rowId));
  }

  /// Show the focus, and keep the bar alive with it.
  void _onFocusChanged() {
    updateKeepAlive();
    setState(() {});
  }

  /// Select the row on Enter or Space, and move the selected one with the left and right arrows.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      widget.onSelected();
      return KeyEventResult.handled;
    }

    final keyboard = HardwareKeyboard.instance;
    final days = key == LogicalKeyboardKey.arrowLeft
        ? -1
        : (key == LogicalKeyboardKey.arrowRight ? 1 : 0);
    if (days == 0 ||
        !widget.isSelected ||
        !widget.isEditable ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        (widget.isMilestone && keyboard.isShiftPressed)) {
      return KeyEventResult.ignored;
    }

    _timelineBloc.add(
      OcptProductionNudgedEvent(
        rowId: widget.rowId,
        isMilestone: widget.isMilestone,
        handle: keyboard.isShiftPressed
            ? OcptProductionDragHandle.deadline
            : OcptProductionDragHandle.move,
        days: days,
      ),
    );
    return KeyEventResult.handled;
  }

  /// Cancel a gesture the bar still holds when it goes away, and release the focus.
  @override
  void dispose() {
    if (_gesture != null && !_timelineBloc.isClosed) {
      _timelineBloc.add(OcptProductionDragCancelledEvent(rowId: widget.rowId));
    }
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }
}

/// The dates shown beside a bar while it is dragged.
class _DragLabel extends StatelessWidget {
  /// The dates.
  final String label;

  /// Class constructor
  const _DragLabel({required this.label});

  /// Build the dates as an [IgnorePointer].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return IgnorePointer(
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.inverseSurface,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onInverseSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The touch target of a knob of the selected bar, which takes a finger or a mouse as soon as it
/// presses, so that no scroll can.
class _KnobHandle extends StatelessWidget {
  /// Where the middle of the knob is, from the left of the target.
  final double centre;

  /// Called with where the pointer took the end.
  final ValueChanged<Offset> onStarted;

  /// Called with where the pointer is.
  final ValueChanged<Offset> onMoved;

  /// Called when the pointer lets go.
  final VoidCallback onDropped;

  /// Called when the gesture is given up.
  final VoidCallback onCancelled;

  /// Class constructor
  const _KnobHandle({
    required this.centre,
    required this.onStarted,
    required this.onMoved,
    required this.onDropped,
    required this.onCancelled,
  });

  /// Build the target as a [Listener].
  @override
  Widget build(BuildContext context) {
    final settings = MediaQuery.maybeGestureSettingsOf(context);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerCancel: (_) => onCancelled(),
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        gestures: {
          _EagerDragRecognizer: GestureRecognizerFactoryWithHandlers<_EagerDragRecognizer>(
            () => _EagerDragRecognizer(
              supportedDevices: {
                ...OcptProductionTimelineBar._touchDevices,
                PointerDeviceKind.mouse,
              },
            ),
            (recognizer) => recognizer
              ..gestureSettings = settings
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = ((details) => onStarted(details.globalPosition))
              ..onUpdate = ((details) => onMoved(details.globalPosition))
              ..onEnd = ((_) => onDropped())
              ..onCancel = onCancelled,
          ),
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: Stack(
            children: [
              Positioned(
                left: centre - OcptProductionTimelineKnob.size / 2,
                top: 0,
                bottom: 0,
                child: const Center(child: OcptProductionTimelineKnob()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A horizontal drag that claims its pointer as it lands, rather than after the slop a scroll
/// would win first.
class _EagerDragRecognizer extends HorizontalDragGestureRecognizer {
  /// Class constructor
  _EagerDragRecognizer({super.supportedDevices});

  /// Follow the pointer and claim it at once.
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
