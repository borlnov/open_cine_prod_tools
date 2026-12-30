// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_place.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_timeline_marks.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_zoom_wheel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_pinch_recognizer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_background_painter.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_label.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_legend.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_row.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The timeline view of the production mode: the names of the rows on the left, and on the right
/// their bars over the days, scrolled both ways.
///
/// Both columns are lists of rows of one height, which follow each other. It opens with today at
/// the first third of the width, or where it was last left, and keeps the day at the centre in
/// place through a change of zoom and the days on screen through a longer axis.
///
/// A pinch of two fingers, or of a trackpad, and Ctrl (Cmd on macOS) with the wheel zoom around
/// where they are.
class OcptProductionTimelineView extends StatefulWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// Whether the centre is at a compact width, the floating button covering the last rows.
  final bool isCompact;

  /// Called with the id of the task tapped.
  final ValueChanged<String> onTaskSelected;

  /// Called with the id of the milestone tapped.
  final ValueChanged<String> onMilestoneSelected;

  /// Class constructor
  const OcptProductionTimelineView({
    super.key,
    required this.state,
    required this.isCompact,
    required this.onTaskSelected,
    required this.onMilestoneSelected,
  });

  /// Create the [_OcptProductionTimelineViewState] holding the scrolls.
  @override
  State<OcptProductionTimelineView> createState() => _OcptProductionTimelineViewState();
}

/// The state of [OcptProductionTimelineView]: the scroll positions and what they were set from.
class _OcptProductionTimelineViewState extends State<OcptProductionTimelineView> {
  /// The width of the floating button's column, with its margin, at the right of the days.
  static const double _floatingButtonRoom = 88;

  /// The width of a knob's target beyond the end of its bar.
  static const double _knobRoom = 32;

  /// The width under which the column of names is the narrow one.
  static const double _narrowWidth = 600;

  /// How long after the last notch of the wheel its width is remembered.
  static const Duration _wheelSettleDelay = Duration(milliseconds: 400);

  /// The change of scale under which a trackpad gesture only scrolls.
  static const double _trackpadZoomThreshold = 0.03;

  /// The area of the days, which the gestures are placed in.
  final GlobalKey _daysArea = GlobalKey();

  /// The width of a day a gesture is at and has not handed to the mode yet, or null.
  double? _liveDayWidth;

  /// The day to keep at [_anchorX] of the area at the next layout, or null to keep the centre.
  OcptProductionTimelinePlace? _anchor;

  /// Where [_anchor] is to be kept.
  double _anchorX = 0;

  /// The width of a day as the pinch or the trackpad gesture started.
  double _pinchStartWidth = 0;

  /// The distance between the fingers as the pinch started.
  double _pinchStartSpan = 1;

  /// The day between the fingers, or under the trackpad's pointer, as the gesture started.
  OcptProductionTimelinePlace? _gestureDay;

  /// How far down the rows were as the gesture started, which it does not move.
  double _gestureRows = 0;

  /// Whether a pinch of two fingers is going on.
  bool _isPinching = false;

  /// Whether a trackpad gesture is zooming.
  bool _isTrackpadZooming = false;

  /// Waits for the wheel to rest before its width is remembered.
  Timer? _wheelSettleTimer;

  /// The vertical scroll of the names.
  late final ScrollController _labels;

  /// The vertical scroll of the bars.
  late final ScrollController _bars;

  /// Where the view was last left, or null when it never was.
  OcptProductionTimelinePlace? _place;

  /// The horizontal scroll of the days, made at the first layout.
  ScrollController? _days;

  /// The bloc the gestures are reported to.
  late final OcptProductionTimelineBloc _timelineBloc;

  /// The bloc of the mode, which the width of a day is handed to.
  late final OcptProductionBloc _modeBloc;

  /// The axis last laid out, or null before the first layout.
  OcptProductionScale? _scale;

  /// The request to show today last answered.
  late int _todayEpoch;

  /// The move of the selection last looked at.
  late int _selectionEpoch;

  /// The id of a row to bring into view and not brought there yet, or null.
  String? _rowToReveal;

  /// The height the list of bars had at the last frame, or null before the first.
  double? _listHeight;

  /// Get the width of a day on screen.
  double get _dayWidth => _liveDayWidth ?? widget.state.dayWidth;

  /// Start following the scrolls and the Escape key.
  @override
  void initState() {
    super.initState();
    _timelineBloc = context.read<OcptProductionTimelineBloc>();
    _modeBloc = context.read<OcptProductionBloc>();
    _todayEpoch = widget.state.todayRequestEpoch;
    _place = _timelineBloc.state.place;
    _selectionEpoch = _timelineBloc.state.answeredSelectionEpoch;
    final rowsOffset = _place?.rowsOffset ?? 0;
    _labels = ScrollController(initialScrollOffset: rowsOffset);
    _bars = ScrollController(initialScrollOffset: rowsOffset);
    if (rowsOffset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _clampRows());
    }
    _labels.addListener(() => _follow(_labels, _bars));
    _bars.addListener(() => _follow(_bars, _labels));
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// Let go of a width of a gesture the mode caught up with, or replaced.
  @override
  void didUpdateWidget(OcptProductionTimelineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.dayWidth != widget.state.dayWidth && !_isPinching && !_isTrackpadZooming) {
      _wheelSettleTimer?.cancel();
      _liveDayWidth = null;
    }
  }

  /// Give up a gesture, and tell where the view was, when it leaves the tree.
  @override
  void deactivate() {
    _commitDayWidth();
    _keepPlace();
    final drag = _timelineBloc.state.drag;
    if (drag != null && !_timelineBloc.isClosed) {
      _timelineBloc.add(OcptProductionDragCancelledEvent(rowId: drag.rowId));
    }
    super.deactivate();
  }

  /// Build the timeline as a [BlocBuilder].
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<OcptProductionTimelineBloc, OcptProductionTimelineState>(
        builder: (context, timeline) => LayoutBuilder(
          builder: (context, constraints) {
            final theme = Theme.of(context);
            final scheme = theme.colorScheme;
            final tr = Tr.of(context);
            final state = widget.state;
            final isNarrow = constraints.maxWidth < _narrowWidth;
            final labelWidth = isNarrow ? 132.0 : 260.0;
            final viewport = math.max(0, constraints.maxWidth - labelWidth - 1).toDouble();
            final scaler = MediaQuery.textScalerOf(context);
            final rowHeight = scaler.scale(isNarrow ? 44 : 32);
            final headerHeight = scaler.scale(44);
            final scale = ocptProductionScaleOf(
              plan: state.plan,
              shootingDays: state.shootingDays,
              today: state.today,
              dayWidth: _dayWidth,
            );
            final rows = ocptProductionRows(
              plan: state.plan,
              filter: state.filter,
              collapsedMilestoneIds: timeline.collapsedMilestoneIds,
            );
            final keys = [for (final row in rows) _keyOf(row)];
            final indexes = {for (var index = 0; index < keys.length; index++) keys[index]: index};
            final days = _syncDays(scale, viewport);
            _lookForRowToReveal(rows, rowHeight, viewport);

            final listPadding = EdgeInsets.only(bottom: widget.isCompact ? 80 : 0);
            final selectedIndex = _indexOfSelection(rows);
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _keepSelectionInView(
                selectedIndex,
                rowHeight,
                viewport: viewport,
                reserve: listPadding.bottom,
              ),
            );
            final behavior = ScrollConfiguration.of(context).copyWith(scrollbars: false);
            final isDesktop = switch (theme.platform) {
              TargetPlatform.linux || TargetPlatform.windows || TargetPlatform.macOS => true,
              TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => false,
            };
            final firstDayOfWeek = MaterialLocalizations.of(context).firstDayOfWeekIndex;
            final spans = ocptShootingSpans(state.shootingDays);
            OcptProductionTimelineBackgroundPainter painter({required bool isForeground}) =>
                OcptProductionTimelineBackgroundPainter(
                  scale: scale,
                  horizontal: days,
                  viewport: viewport,
                  shootingSpans: spans,
                  today: state.today,
                  firstDayOfWeek: firstDayOfWeek,
                  marks: ocptProductionTimelineMarksOf(
                    dayWidth: scale.dayWidth,
                    textScale: scaler.scale(10) / 10,
                  ),
                  isForeground: isForeground,
                  lineColor: isForeground
                      ? scheme.primary
                      : scheme.outlineVariant.withValues(alpha: 0.4),
                  shootingColor: ocptWarningColor(context),
                );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(height: 1, color: scheme.outlineVariant),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: labelWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              height: headerHeight,
                              color: scheme.surfaceContainerLow,
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                tr.productionTimelineHeader,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ScrollConfiguration(
                                behavior: behavior,
                                child: ListView.builder(
                                  key: const Key("production-timeline-labels"),
                                  controller: _labels,
                                  physics: const ClampingScrollPhysics(),
                                  padding: listPadding,
                                  itemExtent: rowHeight,
                                  itemCount: rows.length,
                                  findChildIndexCallback: (key) =>
                                      indexes[(key as ValueKey<String>).value],
                                  itemBuilder: (context, index) => OcptProductionTimelineLabel(
                                    key: ValueKey(keys[index]),
                                    row: rows[index],
                                    state: state,
                                    isNarrow: isNarrow,
                                    onFoldToggled: (milestoneId) => _timelineBloc.add(
                                      OcptProductionFoldToggledEvent(milestoneId: milestoneId),
                                    ),
                                    onTaskSelected: widget.onTaskSelected,
                                    onMilestoneSelected: widget.onMilestoneSelected,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      VerticalDivider(width: 1, color: scheme.outline),
                      Expanded(
                        child: RawGestureDetector(
                          key: _daysArea,
                          behavior: HitTestBehavior.translucent,
                          excludeFromSemantics: true,
                          gestures: _pinchGestures(),
                          child: Listener(
                            onPointerPanZoomStart: _onTrackpadStarted,
                            onPointerPanZoomUpdate: _onTrackpadMoved,
                            onPointerPanZoomEnd: _onTrackpadEnded,
                            child: OcptEditorZoomWheel(
                              onZoomStepRequested: _onWheelZoom,
                              child: Scrollbar(
                                controller: _bars,
                                thumbVisibility: false,
                                notificationPredicate: (notification) =>
                                    notification.metrics.axis == Axis.vertical,
                                child: Scrollbar(
                                  controller: days,
                                  thumbVisibility: isDesktop,
                                  notificationPredicate: (notification) =>
                                      notification.metrics.axis == Axis.horizontal,
                                  // Read below the zoom wheel, whose physics leave it the wheel.
                                  child: Builder(
                                    builder: (context) => ScrollConfiguration(
                                      behavior: ScrollConfiguration.of(context)
                                          .copyWith(scrollbars: false),
                                      child: SingleChildScrollView(
                                        key: const Key("production-timeline-days"),
                                        controller: days,
                                        scrollDirection: Axis.horizontal,
                                        physics: const ClampingScrollPhysics(),
                                        child: SizedBox(
                                          width: math.max(scale.width, viewport),
                                          child: CustomPaint(
                                            painter: painter(isForeground: false),
                                            foregroundPainter: painter(isForeground: true),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.stretch,
                                              children: [
                                                OcptProductionTimelineHeader(
                                                  scale: scale,
                                                  horizontal: days,
                                                  viewport: viewport,
                                                  height: headerHeight,
                                                ),
                                                Expanded(
                                                  child: ListView.builder(
                                                    controller: _bars,
                                                    physics: const ClampingScrollPhysics(),
                                                    padding: listPadding,
                                                    itemExtent: rowHeight,
                                                    itemCount: rows.length,
                                                    findChildIndexCallback: (key) =>
                                                        indexes[(key as ValueKey<String>).value],
                                                    itemBuilder: (context, index) =>
                                                        OcptProductionTimelineRow(
                                                          key: ValueKey(keys[index]),
                                                          row: rows[index],
                                                          state: state,
                                                          timeline: timeline,
                                                          scale: scale,
                                                          height: rowHeight,
                                                          horizontal: days,
                                                          viewport: viewport,
                                                          onTaskSelected: widget.onTaskSelected,
                                                          onMilestoneSelected:
                                                              widget.onMilestoneSelected,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isNarrow) const OcptProductionTimelineLegend(),
              ],
            );
          },
        ),
      );

  /// Tell the bloc where the view is, unless it was never laid out.
  void _keepPlace() {
    final scale = _scale;
    final days = _days;
    if (scale == null ||
        days == null ||
        !days.hasClients ||
        !_bars.hasClients ||
        _timelineBloc.isClosed) {
      return;
    }

    _timelineBloc.add(
      OcptProductionPlaceLeftEvent(
        place: ocptProductionPlaceAt(scale: scale, x: days.offset, rowsOffset: _bars.offset),
        answeredSelectionEpoch: _selectionEpoch,
      ),
    );
  }

  /// Bring the rows back within what the list holds, which may be fewer than when they were left.
  void _clampRows() {
    if (mounted && _bars.hasClients && _bars.offset > _bars.position.maxScrollExtent) {
      _bars.jumpTo(_bars.position.maxScrollExtent);
    }
  }

  /// Hand the width a gesture settled on to the mode, which remembers it.
  void _commitDayWidth() {
    _wheelSettleTimer?.cancel();
    final dayWidth = _liveDayWidth;
    if (dayWidth == null) {
      return;
    }

    if (dayWidth == widget.state.dayWidth) {
      _liveDayWidth = null;
      return;
    }

    if (!_modeBloc.isClosed) {
      _modeBloc.add(OcptProductionDayWidthSelectedEvent(dayWidth: dayWidth));
    }
  }

  /// Get the day shown at [x] of the area of the days, or null before the first layout.
  OcptProductionTimelinePlace? _placeAt(double x) {
    final scale = _scale;
    final days = _days;
    if (scale == null || days == null || !days.hasClients) {
      return null;
    }

    return ocptProductionPlaceAt(scale: scale, x: days.offset + x);
  }

  /// Get [global] counted from the left edge of the area of the days.
  double _areaX(Offset global) {
    final box = _daysArea.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global).dx ?? 0;
  }

  /// Make a day [dayWidth] wide with [day] at [x] of the area.
  void _zoomTo(double dayWidth, {required OcptProductionTimelinePlace day, required double x}) {
    final scale = _scale;
    final days = _days;
    if (scale == null || days == null || !days.hasClients) {
      return;
    }

    final clamped = ocptProductionClampedDayWidth(dayWidth);
    if (clamped == _dayWidth && _anchor == null) {
      // The fingers moved without the width changing: no layout follows.
      final target = ocptProductionXOfPlace(scale: scale, place: day) - x;
      days.jumpTo(target.clamp(0, days.position.maxScrollExtent).toDouble());
      return;
    }

    setState(() {
      _liveDayWidth = clamped;
      _anchor = day;
      _anchorX = x;
    });
  }

  /// Stop the scrolls a finger or a trackpad may have started, leaving them where they are.
  void _holdScrolls() {
    final days = _days;
    if (days != null && days.hasClients) {
      days.jumpTo(days.offset);
    }
    if (_bars.hasClients) {
      _bars.jumpTo(math.min(_gestureRows, _bars.position.maxScrollExtent));
    }
  }

  /// Start a pinch whose fingers are [span] apart around [focal].
  void _onPinchStarted(Offset focal, double span) {
    final day = _placeAt(_areaX(focal));
    if (day == null) {
      return;
    }

    _isPinching = true;
    _gestureDay = day;
    _gestureRows = _bars.hasClients ? _bars.offset : 0;
    _pinchStartWidth = _dayWidth;
    _pinchStartSpan = math.max(span, 1);
    _holdScrolls();
  }

  /// Follow the fingers, keeping the day they started on between them.
  void _onPinchMoved(Offset focal, double span) {
    final day = _gestureDay;
    if (!_isPinching || day == null) {
      return;
    }

    // The second finger landed on a knob, which took it as the pinch started.
    if (_timelineBloc.state.drag != null) {
      _onPinchEnded();
      return;
    }

    _holdScrolls();
    _zoomTo(_pinchStartWidth * span / _pinchStartSpan, day: day, x: _areaX(focal));
  }

  /// End the pinch and remember its width.
  void _onPinchEnded() {
    if (_isPinching) {
      _isPinching = false;
      _commitDayWidth();
    }
  }

  /// Note where a trackpad gesture starts from.
  void _onTrackpadStarted(PointerPanZoomStartEvent event) {
    _isTrackpadZooming = false;
    _gestureRows = _bars.hasClients ? _bars.offset : 0;
    _pinchStartWidth = _dayWidth;
    _gestureDay = _placeAt(event.localPosition.dx);
  }

  /// Zoom around the pointer once a trackpad gesture pinches, and leave a scroll to the scrolls.
  void _onTrackpadMoved(PointerPanZoomUpdateEvent event) {
    final day = _gestureDay;
    if (day == null ||
        _timelineBloc.state.drag != null ||
        (!_isTrackpadZooming && (event.scale - 1).abs() < _trackpadZoomThreshold)) {
      return;
    }

    _isTrackpadZooming = true;
    _holdScrolls();
    _zoomTo(_pinchStartWidth * event.scale, day: day, x: event.localPosition.dx);
  }

  /// End a trackpad gesture and remember its width.
  void _onTrackpadEnded(PointerPanZoomEndEvent event) {
    if (_isTrackpadZooming) {
      _isTrackpadZooming = false;
      _commitDayWidth();
    }
  }

  /// Zoom by one notch of the wheel around [position].
  void _onWheelZoom(int direction, Offset position) {
    final day = _placeAt(position.dx);
    if (day == null || _timelineBloc.state.drag != null) {
      return;
    }

    _zoomTo(_dayWidth * math.pow(ocptProductionZoomStep, direction), day: day, x: position.dx);
    _wheelSettleTimer?.cancel();
    _wheelSettleTimer = Timer(_wheelSettleDelay, _commitDayWidth);
  }

  /// Get the gestures of two fingers over the days.
  Map<Type, GestureRecognizerFactory> _pinchGestures() => {
    OcptProductionPinchRecognizer:
        GestureRecognizerFactoryWithHandlers<OcptProductionPinchRecognizer>(
          () => OcptProductionPinchRecognizer(
            supportedDevices: {PointerDeviceKind.touch, PointerDeviceKind.stylus},
          ),
          (recognizer) => recognizer
            ..canStart = (() => _timelineBloc.state.drag == null)
            ..onStarted = _onPinchStarted
            ..onMoved = _onPinchMoved
            ..onEnded = _onPinchEnded,
        ),
  };

  /// Get the place of the selected row in [rows], or null when none holds it.
  int? _indexOfSelection(List<OcptProductionRow> rows) {
    final selectionId = widget.state.selection?.id;
    final index = selectionId == null
        ? -1
        : rows.indexWhere(
            (row) => switch (row) {
              OcptProductionMilestoneRow(:final milestone) => milestone?.id == selectionId,
              OcptProductionTaskRow(:final task) => task.id == selectionId,
            },
          );
    return index < 0 ? null : index;
  }

  /// Scroll the rows just enough for the selected one, at [index], to stay in view when the list
  /// got shorter, as it does above the sheet of a phone. It also clears the floating button, which
  /// covers [reserve] at the bottom, when the knob of its bar would be under it.
  void _keepSelectionInView(
    int? index,
    double rowHeight, {
    required double viewport,
    required double reserve,
  }) {
    if (!mounted || !_bars.hasClients) {
      return;
    }

    final position = _bars.position;
    final height = position.viewportDimension;
    final previous = _listHeight;
    _listHeight = height;
    if (previous == null || height >= previous || index == null) {
      return;
    }

    final top = index * rowHeight;
    final bottom = top + rowHeight;
    if (top < position.pixels || bottom > position.pixels + previous) {
      return;
    }

    final covered = _isSelectionUnderButton(viewport)
        ? math.min(reserve, math.max(0, height - rowHeight))
        : 0;
    if (bottom > position.pixels + height - covered) {
      _bars.jumpTo(math.min(bottom - height + covered, position.maxScrollExtent));
    }
  }

  /// Tell whether the deadline knob of the selected task is under the floating button's column, in
  /// a [viewport] wide window.
  bool _isSelectionUnderButton(double viewport) {
    final task = widget.state.selectedTask;
    final scale = _scale;
    final days = _days;
    if (task == null || scale == null || days == null || !days.hasClients) {
      return false;
    }

    final end =
        scale.xOf(ocptTaskShownDates(task).deadline) + scale.dayWidth - days.offset + _knobRoom;
    return end > viewport - _floatingButtonRoom && end - _knobRoom < viewport;
  }

  /// Get what identifies [row] in both lists.
  String _keyOf(OcptProductionRow row) => switch (row) {
    OcptProductionMilestoneRow(:final milestone) => "milestone:${milestone?.id}",
    OcptProductionTaskRow(:final task) => "task:${task.id}",
  };

  /// Get the horizontal scroll, set for [scale] in a [viewport] wide window: where the view was
  /// left, or at today, on the first layout, otherwise where the days on screen stay. A request
  /// for today is answered once the frame is over.
  ///
  /// The position is corrected before the days are laid out, so no frame shows them elsewhere, and
  /// the layout starts a running scroll again from there.
  ScrollController _syncDays(OcptProductionScale scale, double viewport) {
    final days = _days ??= ScrollController(initialScrollOffset: _openingOffset(scale, viewport));
    final previous = _scale;
    final isTodayAsked = widget.state.todayRequestEpoch != _todayEpoch;
    _todayEpoch = widget.state.todayRequestEpoch;
    _scale = scale;

    final anchor = _anchor;
    _anchor = null;
    if (days.hasClients && previous != null && (previous != scale || anchor != null)) {
      final position = days.position;
      final kept = anchor == null
          ? ocptProductionKeptOffset(
              previous: previous,
              next: scale,
              offset: position.pixels,
              viewport: viewport,
            )
          : (ocptProductionXOfPlace(scale: scale, place: anchor) - _anchorX)
                .clamp(0, math.max(0, scale.width - viewport))
                .toDouble();
      position.correctBy(kept - position.pixels);
    }

    if (isTodayAsked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showToday(viewport));
    }

    return days;
  }

  /// Get the offset the view opens at: where it was left, otherwise at today.
  double _openingOffset(OcptProductionScale scale, double viewport) {
    final place = _place;
    if (place == null) {
      return _todayOffset(scale, viewport);
    }

    return ocptProductionXOfPlace(
      scale: scale,
      place: place,
    ).clamp(0, math.max(0, scale.width - viewport)).toDouble();
  }

  /// Get the offset showing today in a [viewport] wide window over [scale].
  double _todayOffset(OcptProductionScale scale, double viewport) =>
      ocptProductionTodayOffset(scale: scale, today: widget.state.today, viewport: viewport);

  /// Jump to today, which stops a running scroll and tells what follows it, the scrollbar among
  /// them.
  void _showToday(double viewport) {
    final scale = _scale;
    final days = _days;
    if (!mounted || scale == null || days == null || !days.hasClients) {
      return;
    }

    days.jumpTo(_todayOffset(scale, viewport).clamp(0, days.position.maxScrollExtent).toDouble());
  }

  /// Note a row to bring into view, and bring it there once [rows] hold it.
  void _lookForRowToReveal(List<OcptProductionRow> rows, double rowHeight, double viewport) {
    final state = widget.state;
    if (state.selectionEpoch != _selectionEpoch) {
      _selectionEpoch = state.selectionEpoch;
      _rowToReveal = state.selectionCause.bringsIntoView ? state.selection?.id : null;
    }

    final rowId = _rowToReveal;
    if (rowId == null) {
      return;
    }

    for (var index = 0; index < rows.length; index++) {
      final date = switch (rows[index]) {
        OcptProductionMilestoneRow(:final milestone) when milestone?.id == rowId => milestone?.date,
        OcptProductionTaskRow(:final task) when task.id == rowId => ocptTaskShownDates(task).start,
        _ => null,
      };
      if (date != null) {
        _rowToReveal = null;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reveal(index * rowHeight, rowHeight, date, viewport),
        );
        return;
      }
    }
  }

  /// Scroll to the row at [top], [rowHeight] high, and to its first day [date], unless both show.
  void _reveal(double top, double rowHeight, DateTime date, double viewport) {
    final scale = _scale;
    final days = _days;
    if (!mounted || scale == null || days == null || !days.hasClients || !_bars.hasClients) {
      return;
    }

    final bars = _bars.position;
    if (top < bars.pixels || top + rowHeight > bars.pixels + bars.viewportDimension) {
      _bars.jumpTo(math.min(top, bars.maxScrollExtent));
    }

    final x = scale.xOf(date);
    if (x < days.offset || x + scale.dayWidth > days.offset + viewport) {
      days.jumpTo((x - viewport / 3).clamp(0, days.position.maxScrollExtent).toDouble());
    }
  }

  /// Bring [follower] where [leader] is.
  void _follow(ScrollController leader, ScrollController follower) {
    if (follower.hasClients && follower.offset != leader.offset) {
      follower.jumpTo(leader.offset);
    }
  }

  /// Give up the gesture in progress on Escape.
  bool _onKey(KeyEvent event) {
    final drag = _timelineBloc.state.drag;
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape || drag == null) {
      return false;
    }

    _timelineBloc.add(OcptProductionDragCancelledEvent(rowId: drag.rowId));
    return true;
  }

  /// Release the scrolls and the key handler.
  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _wheelSettleTimer?.cancel();
    _labels.dispose();
    _bars.dispose();
    _days?.dispose();
    super.dispose();
  }
}
