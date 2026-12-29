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
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_board_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_board_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_column.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_snap_physics.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_hold_draggable.dart';

/// The board view of the production mode: the tasks in one column per status, a card moved from
/// one to another by dragging it or from its menu.
///
/// On a phone each column takes most of the width and the columns scroll, stopping on each. A card
/// held near an edge brings the next column.
class OcptProductionBoardView extends StatefulWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// Called with the id of the task tapped.
  final ValueChanged<String> onTaskSelected;

  /// Class constructor
  const OcptProductionBoardView({super.key, required this.state, required this.onTaskSelected});

  /// Create the [_OcptProductionBoardViewState] holding the drag and the scroll.
  @override
  State<OcptProductionBoardView> createState() => _OcptProductionBoardViewState();
}

/// The state of [OcptProductionBoardView]: where the pointer of a drag is, and the scroll across
/// the columns.
class _OcptProductionBoardViewState extends State<OcptProductionBoardView> {
  /// The width of a column on a phone, as a part of the board's.
  static const double _phoneColumnFraction = 0.85;

  /// The narrowest a column gets on a wider window.
  static const double _minColumnWidth = 220;

  /// The space between two columns.
  static const double _gap = 12;

  /// The width of the zone at each edge that brings the next column.
  static const double _edgeZone = 40;

  /// How long a card stays at an edge before the next column comes.
  static const Duration _edgeDelay = Duration(milliseconds: 500);

  /// How far a mouse may move and still have clicked.
  static const double _clickSlop = 8;

  /// The scroll across the columns.
  final ScrollController _columns = ScrollController();

  /// The key of each column, to find the one under the pointer.
  final Map<OcptTaskStatus, GlobalKey> _columnKeys = {
    for (final status in OcptTaskStatus.values) status: GlobalKey(),
  };

  /// The key of the part of the view the columns show in.
  final GlobalKey _boardKey = GlobalKey();

  /// Whether the preview of the drag in progress is still to be drawn.
  final ValueNotifier<bool> _isDragShown = ValueNotifier(false);

  /// The bloc the drags are reported to.
  late final OcptProductionBoardBloc _boardBloc;

  /// The distance from one column to the next, from the last layout.
  double _columnExtent = 0;

  /// The pointer put down on each card, by the id of its task: where and by what it was pressed.
  final Map<String, PointerDownEvent> _presses = {};

  /// The pointer holding the dragged card, or null.
  PointerDownEvent? _pressed;

  /// The id of the task whose card is held, or null.
  String? _draggedTaskId;

  /// The status the held card was taken from.
  OcptTaskStatus? _draggedFrom;

  /// Where the pointer of the drag is.
  Offset _pointer = Offset.zero;

  /// The status of the column under the held card, or null.
  OcptTaskStatus? _hovered;

  /// The timer bringing the next column while a card is held at an edge, or null.
  Timer? _edgeTimer;

  /// The side the held card is at: -1 the left edge, 1 the right one, 0 neither.
  int _edgeSide = 0;

  /// The move of the selection last looked at, or null before the first build.
  int? _selectionEpoch;

  /// The id of a task to bring into view and not brought there yet, or null.
  String? _taskToReveal;

  /// Start following the scroll and the Escape key.
  @override
  void initState() {
    super.initState();
    _boardBloc = context.read<OcptProductionBoardBloc>();
    _columns.addListener(_onColumnsScrolled);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// Give up a drag when the view leaves the tree. Its preview is taken down by [dispose]: nothing
  /// outside the view can be rebuilt from here.
  @override
  void deactivate() {
    final taskId = _draggedTaskId;
    if (taskId != null) {
      if (!_boardBloc.isClosed) {
        _boardBloc.add(OcptProductionCardDragCancelledEvent(taskId: taskId));
      }
      _forgetDrag();
    }
    super.deactivate();
  }

  /// Build the board as a [BlocConsumer].
  @override
  Widget build(BuildContext context) =>
      BlocConsumer<OcptProductionBoardBloc, OcptProductionBoardState>(
        listenWhen: (previous, next) => previous.draggedTaskId != next.draggedTaskId,
        listener: (context, board) {
          if (board.draggedTaskId == null) {
            _endDrag();
          }
        },
        builder: (context, board) => LayoutBuilder(
          builder: (context, constraints) {
            final state = widget.state;
            final isPhone = ocptIsPhoneWidth(MediaQuery.sizeOf(context).width);
            final available = constraints.maxWidth - 32;
            final width = isPhone
                ? constraints.maxWidth * _phoneColumnFraction
                : math.max(_minColumnWidth, (available - 2 * _gap) / 3);
            _columnExtent = width + _gap;

            final plan = board.shownPlanOf(state.plan);
            final columns = ocptProductionBoard(plan: plan, filter: state.filter);
            final milestones = {for (final milestone in plan.milestones) milestone.id: milestone};
            _lookForTaskToReveal(columns);

            return Listener(
              key: _boardKey,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerCancel,
              child: SingleChildScrollView(
                key: const Key("production-board"),
                controller: _columns,
                scrollDirection: Axis.horizontal,
                physics: isPhone ? OcptProductionSnapPhysics(extent: _columnExtent) : null,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SizedBox(
                  height: math.max(0, constraints.maxHeight - 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, column) in columns.entries.indexed) ...[
                        if (index > 0) const SizedBox(width: _gap),
                        SizedBox(
                          key: _columnKeys[column.key],
                          width: width,
                          child: OcptProductionBoardColumn(
                            status: column.key,
                            tasks: column.value,
                            isHovered: board.draggedTaskId != null && _hovered == column.key,
                            revealedTaskId: _taskToReveal,
                            onRevealed: () => _taskToReveal = null,
                            cardBuilder: (task, key) => _OcptProductionBoardEntry(
                              key: key,
                              task: task,
                              milestone: milestones[task.milestoneId],
                              state: state,
                              isHeld: board.draggedTaskId == task.id,
                              width: width - 16,
                              isDragShown: _isDragShown,
                              onTap: () => widget.onTaskSelected(task.id),
                              isDraggable:
                                  board.draggedTaskId == null || board.draggedTaskId == task.id,
                              onPressed: (event) => _onCardPressed(task.id, event),
                              onDragStarted: () => _onDragStarted(task),
                              onStatusPicked: state.isPreviewingVersion
                                  ? null
                                  : (status) => _boardBloc.add(
                                      OcptProductionCardMoveRequestedEvent(
                                        taskId: task.id,
                                        status: status,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );

  /// Note a task to bring into view, and bring its column there once [columns] hold it.
  void _lookForTaskToReveal(Map<OcptTaskStatus, List<OcptTask>> columns) {
    final state = widget.state;
    if (state.selectionEpoch != _selectionEpoch) {
      _selectionEpoch = state.selectionEpoch;
      final selection = state.selection;
      _taskToReveal =
          state.selectionCause.bringsIntoView && selection is OcptProductionTaskSelection
          ? selection.id
          : null;
    }

    final taskId = _taskToReveal;
    if (taskId == null) {
      return;
    }

    for (final (index, column) in columns.values.indexed) {
      if (column.any((task) => task.id == taskId)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _revealColumn(index));
        return;
      }
    }
  }

  /// Scroll to the column [index], unless it already shows whole.
  void _revealColumn(int index) {
    if (!mounted || !_columns.hasClients) {
      return;
    }

    final position = _columns.position;
    final left = index * _columnExtent;
    final right = left + _columnExtent - _gap + 32;
    if (left < position.pixels || right > position.pixels + position.viewportDimension) {
      _columns.jumpTo(math.min(left, position.maxScrollExtent));
    }
  }

  /// Note where the card of the task [taskId] was pressed.
  void _onCardPressed(String taskId, PointerDownEvent event) {
    if (_draggedTaskId != taskId) {
      _presses[taskId] = event;
    }
  }

  /// Take hold of the card of [task], unless another one is held.
  void _onDragStarted(OcptTask task) {
    if (_draggedTaskId != null) {
      return;
    }

    _pressed = _presses[task.id];
    _draggedTaskId = task.id;
    _draggedFrom = task.status;
    _pointer = _pressed?.position ?? Offset.zero;
    _hovered = null;
    _isDragShown.value = true;
    _boardBloc.add(OcptProductionCardTakenEvent(taskId: task.id));
  }

  /// Follow the pointer of the drag.
  void _onPointerMove(PointerMoveEvent event) {
    if (_draggedTaskId == null || event.pointer != _pressed?.pointer) {
      return;
    }

    _pointer = event.position;
    _updateHover();
    _updateEdge();
  }

  /// Drop the held card where the pointer is let go. A mouse that hardly moved has clicked.
  void _onPointerUp(PointerUpEvent event) {
    final taskId = _draggedTaskId;
    final pressed = _pressed;
    if (taskId == null || event.pointer != pressed?.pointer) {
      return;
    }

    _pointer = event.position;
    final status = _statusAtPointer();
    final isClick =
        pressed!.kind == PointerDeviceKind.mouse &&
        status == _draggedFrom &&
        (event.position - pressed.position).distance < _clickSlop;
    _boardBloc.add(OcptProductionCardDroppedEvent(taskId: taskId, status: status));
    _endDrag();
    if (isClick) {
      widget.onTaskSelected(taskId);
    }
  }

  /// Give the drag up when its pointer is taken away.
  void _onPointerCancel(PointerCancelEvent event) {
    if (_draggedTaskId != null && event.pointer == _pressed?.pointer) {
      _cancelDrag();
    }
  }

  /// Give up the drag in progress.
  void _cancelDrag() {
    final taskId = _draggedTaskId;
    if (taskId != null && !_boardBloc.isClosed) {
      _boardBloc.add(OcptProductionCardDragCancelledEvent(taskId: taskId));
    }
    _endDrag();
  }

  /// Forget the drag and take its preview down.
  void _endDrag() {
    _forgetDrag();
    _isDragShown.value = false;
  }

  /// Forget the drag and the column it was over, which the next build no longer lights.
  void _forgetDrag() {
    _edgeTimer?.cancel();
    _edgeTimer = null;
    _edgeSide = 0;
    _draggedTaskId = null;
    _hovered = null;
  }

  /// Get the status of the column under the pointer, or null outside them all.
  OcptTaskStatus? _statusAtPointer() {
    if (!_holds(_boardKey, _pointer)) {
      return null;
    }

    for (final entry in _columnKeys.entries) {
      if (_holds(entry.value, _pointer)) {
        return entry.key;
      }
    }

    return null;
  }

  /// Tell whether the render box of [key] covers the point [position] of the screen.
  bool _holds(GlobalKey key, Offset position) {
    final box = key.currentContext?.findRenderObject();
    return box is RenderBox && box.paintBounds.contains(box.globalToLocal(position));
  }

  /// Light the column under the pointer.
  void _updateHover() {
    final status = _statusAtPointer();
    if (status != _hovered) {
      setState(() => _hovered = status);
    }
  }

  /// Start or stop bringing the next column, according to the edge the pointer is at.
  void _updateEdge() {
    final box = _boardKey.currentContext?.findRenderObject();
    if (box is! RenderBox) {
      return;
    }

    final x = box.globalToLocal(_pointer).dx;
    final side = x < _edgeZone ? -1 : (x > box.size.width - _edgeZone ? 1 : 0);
    if (side == _edgeSide) {
      return;
    }

    _edgeSide = side;
    _edgeTimer?.cancel();
    _edgeTimer = side == 0 ? null : Timer.periodic(_edgeDelay, (_) => _bringColumn(side));
  }

  /// Scroll one column towards [side].
  void _bringColumn(int side) {
    if (!_columns.hasClients) {
      return;
    }

    final position = _columns.position;
    final target = (((position.pixels / _columnExtent).round() + side) * _columnExtent)
        .clamp(0, position.maxScrollExtent)
        .toDouble();
    if (target != position.pixels) {
      unawaited(
        _columns.animateTo(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  /// Light the column that came under a pointer standing still.
  void _onColumnsScrolled() {
    if (_draggedTaskId != null) {
      _updateHover();
    }
  }

  /// Give up the drag in progress on Escape.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        _draggedTaskId == null) {
      return false;
    }

    _cancelDrag();
    return true;
  }

  /// Release the scroll, the timer and the key handler.
  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _edgeTimer?.cancel();
    _columns.dispose();
    // A drag outlives the view that started it: its preview is emptied once the frame is over.
    final isDragShown = _isDragShown;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      isDragShown
        ..value = false
        ..dispose();
    });
    super.dispose();
  }
}

/// A card of the board with what moves it: the drag, and the menu of the two other statuses. Both
/// are withheld when no status can be picked.
class _OcptProductionBoardEntry extends StatelessWidget {
  /// The task.
  final OcptTask task;

  /// The milestone the task is under, or null when it has none.
  final OcptMilestone? milestone;

  /// The mode's state.
  final OcptProductionState state;

  /// Whether this card is the one held.
  final bool isHeld;

  /// The width of the card.
  final double width;

  /// Whether the preview of the drag is still to be drawn.
  final ValueNotifier<bool> isDragShown;

  /// Called when the card is tapped.
  final VoidCallback onTap;

  /// Whether a drag of the card may start: false while another one is held.
  final bool isDraggable;

  /// Called with the pointer put down on the card.
  final ValueChanged<PointerDownEvent> onPressed;

  /// Called when a drag of the card starts.
  final VoidCallback onDragStarted;

  /// Called with the status picked from the menu, or null to withhold the menu and the drag.
  final ValueChanged<OcptTaskStatus>? onStatusPicked;

  /// Class constructor
  const _OcptProductionBoardEntry({
    super.key,
    required this.task,
    required this.milestone,
    required this.state,
    required this.isHeld,
    required this.width,
    required this.isDragShown,
    required this.onTap,
    required this.isDraggable,
    required this.onPressed,
    required this.onDragStarted,
    required this.onStatusPicked,
  });

  /// Build the entry as a [Stack].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onPicked = onStatusPicked;
    final people = <OcptPerson>[
      for (final person in state.people)
        if (task.assigneeIds.contains(person.id)) person,
    ];
    final selection = state.selection;
    final isSelected = selection is OcptProductionTaskSelection && selection.id == task.id;
    final card = OcptProductionBoardCard(
      task: task,
      milestone: milestone,
      people: people,
      today: state.today,
      isSelected: isSelected,
      hasMenu: onPicked != null,
      onTap: onTap,
    );
    if (onPicked == null) {
      return card;
    }

    return Stack(
      children: [
        Listener(
          onPointerDown: onPressed,
          child: OcptHoldDraggable<String>(
            data: task.id,
            maxSimultaneousDrags: isDraggable ? null : 0,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: onDragStarted,
            feedback: ValueListenableBuilder<bool>(
              valueListenable: isDragShown,
              builder: (context, isShown, child) => isShown ? child! : const SizedBox.shrink(),
              child: SizedBox(
                width: width,
                child: Opacity(
                  opacity: 0.9,
                  child: OcptProductionBoardCard(
                    task: task,
                    milestone: milestone,
                    people: people,
                    today: state.today,
                    isSelected: isSelected,
                    hasMenu: false,
                    onTap: null,
                  ),
                ),
              ),
            ),
            childWhenDragging: isHeld ? Opacity(opacity: 0.35, child: card) : card,
            child: card,
          ),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: MenuAnchor(
            menuChildren: [
              for (final status in OcptTaskStatus.values)
                if (status != task.status)
                  MenuItemButton(
                    onPressed: () => onPicked(status),
                    child: Text(tr.productionBoardMoveTo(ocptTaskStatusLabel(tr, status))),
                  ),
            ],
            builder: (context, controller, _) => IconButton(
              onPressed: () => controller.isOpen ? controller.close() : controller.open(),
              tooltip: tr.productionBoardCardMenuTooltip(ocptTaskTitleLabel(tr, task)),
              icon: const Icon(Icons.more_vert, size: 16),
            ),
          ),
        ),
      ],
    );
  }
}
