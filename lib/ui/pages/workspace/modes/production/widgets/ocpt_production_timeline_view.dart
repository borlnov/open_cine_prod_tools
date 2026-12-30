// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_place.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_state.dart';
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
  /// The width under which the column of names is the narrow one.
  static const double _narrowWidth = 600;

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

  /// The axis last laid out, or null before the first layout.
  OcptProductionScale? _scale;

  /// The request to show today last answered.
  late int _todayEpoch;

  /// The move of the selection last looked at.
  late int _selectionEpoch;

  /// The id of a row to bring into view and not brought there yet, or null.
  String? _rowToReveal;

  /// Start following the scrolls and the Escape key.
  @override
  void initState() {
    super.initState();
    _timelineBloc = context.read<OcptProductionTimelineBloc>();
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

  /// Give up a gesture, and tell where the view was, when it leaves the tree.
  @override
  void deactivate() {
    _keepPlace();
    final drag = _timelineBloc.state.drag;
    if (drag != null && !_timelineBloc.isClosed) {
      _timelineBloc.add(OcptProductionDragCancelledEvent(rowId: drag.rowId));
    }
    super.deactivate();
  }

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
              zoom: state.zoom,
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
                            child: ScrollConfiguration(
                              behavior: behavior,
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
                                                  onMilestoneSelected: widget.onMilestoneSelected,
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
                    ],
                  ),
                ),
                if (!isNarrow) const OcptProductionTimelineLegend(),
              ],
            );
          },
        ),
      );

  /// Get what identifies [row] in both lists.
  String _keyOf(OcptProductionRow row) => switch (row) {
    OcptProductionMilestoneRow(:final milestone) => "milestone:${milestone?.id}",
    OcptProductionTaskRow(:final task) => "task:${task.id}",
  };

  /// Get the horizontal scroll, set for [scale] in a [viewport] wide window: where the view was
  /// left, or at today, on the first layout, otherwise where the days on screen stay. A request for today is answered once the
  /// frame is over.
  ///
  /// The position is corrected before the days are laid out, so no frame shows them elsewhere, and
  /// the layout starts a running scroll again from there.
  ScrollController _syncDays(OcptProductionScale scale, double viewport) {
    final days = _days ??= ScrollController(initialScrollOffset: _openingOffset(scale, viewport));
    final previous = _scale;
    final isTodayAsked = widget.state.todayRequestEpoch != _todayEpoch;
    _todayEpoch = widget.state.todayRequestEpoch;
    _scale = scale;

    if (days.hasClients && previous != null && previous != scale) {
      final position = days.position;
      final kept = ocptProductionKeptOffset(
        previous: previous,
        next: scale,
        offset: position.pixels,
        viewport: viewport,
      );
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
    _labels.dispose();
    _bars.dispose();
    _days?.dispose();
    super.dispose();
  }
}
