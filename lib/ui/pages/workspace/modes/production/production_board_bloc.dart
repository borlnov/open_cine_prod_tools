// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/mixin_ocpt_production_plan_writes.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_board_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';

/// The bloc of the production mode's board: the card held, and the status written when it is
/// dropped or picked from its menu.
///
/// A status is written once, and the card stays in its new column until the plan is read again. A
/// drag is given up, without a write, when its task goes away or a version is previewed.
class OcptProductionBoardBloc
    extends AbsOcptViewBloc<OcptProductionBoardState, OcptProductionState, OcptProductionBloc>
    with MixinOcptProductionPlanWrites<OcptProductionBoardState> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// Get the manager used to access the project currently open.
  @override
  OcptProjectsManager get projectsManager => _projectsManager;

  /// {@macro open_cine_prod_tools.viewBlocConstructor}
  OcptProductionBoardBloc({required super.modeBloc, OcptProjectsManager? projectsManager})
    : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
      super(const OcptProductionBoardState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptProductionCardTakenEvent>(_onCardTaken);
    on<OcptProductionCardDroppedEvent>(_onCardDropped);
    on<OcptProductionCardDragCancelledEvent>(_onDragCancelled);
    on<OcptProductionCardMoveRequestedEvent>(_onMoveRequested);
  }

  /// Drop what the plan read again no longer holds.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptProductionState> event,
    Emitter<OcptProductionBoardState> emitter,
  ) async {
    final taskIds = {for (final task in modeBloc.state.plan.tasks) task.id};
    final isPreviewing = modeBloc.state.isPreviewingVersion;
    var draggedTaskId = state.draggedTaskId;
    if (isPreviewing || (draggedTaskId != null && !taskIds.contains(draggedTaskId))) {
      draggedTaskId = null;
    }

    final unread = event.hasReloaded ? state.unreadTaskIds : const <String>{};
    final heldStatuses = {...state.heldStatuses}
      ..removeWhere(
        (taskId, _) => isPreviewing || !taskIds.contains(taskId) || unread.contains(taskId),
      );

    emitter(
      state.copyWithModeChange(
        draggedTaskId: draggedTaskId,
        heldStatuses: heldStatuses,
        unreadTaskIds: {...state.unreadTaskIds}..removeAll(unread),
      ),
    );
  }

  /// Take hold of a card, unless one is held already, a version is previewed or the task is gone.
  Future<void> _onCardTaken(
    OcptProductionCardTakenEvent event,
    Emitter<OcptProductionBoardState> emitter,
  ) async {
    if (state.draggedTaskId != null ||
        modeBloc.state.isPreviewingVersion ||
        _taskOf(event.taskId) == null) {
      return;
    }

    emitter(state.copyWithCardTaken(taskId: event.taskId));
  }

  /// Move the card held to the column it was dropped on.
  Future<void> _onCardDropped(
    OcptProductionCardDroppedEvent event,
    Emitter<OcptProductionBoardState> emitter,
  ) async {
    final taskId = state.draggedTaskId;
    if (taskId == null || taskId != event.taskId) {
      return;
    }

    final status = event.status;
    final task = _taskOf(taskId);
    // Let go of in the very state that moves the card, so that it never shows back in its place.
    if (status == null || task == null || !_isMove(task, status)) {
      emitter(state.copyWithoutDrag());
      return;
    }

    await _move(taskId, status, emitter);
  }

  /// Give up the drag in progress.
  Future<void> _onDragCancelled(
    OcptProductionCardDragCancelledEvent event,
    Emitter<OcptProductionBoardState> emitter,
  ) async {
    if (state.draggedTaskId == event.taskId) {
      emitter(state.copyWithoutDrag());
    }
  }

  /// Move a task to the status picked from its menu.
  Future<void> _onMoveRequested(
    OcptProductionCardMoveRequestedEvent event,
    Emitter<OcptProductionBoardState> emitter,
  ) => _move(event.taskId, event.status, emitter);

  /// Hold the task [taskId] at [status], write it, then let go of it once the plan is read again,
  /// or at once when the write failed. Nothing is written where the card already stands.
  Future<void> _move(
    String taskId,
    OcptTaskStatus status,
    Emitter<OcptProductionBoardState> emitter,
  ) async {
    final task = _taskOf(taskId);
    if (task == null || !_isMove(task, status)) {
      return;
    }

    emitter(state.copyWithMoved(taskId: taskId, status: status));

    Future<OcptDatabaseOutcome> write(OcptProjectDatabase database) => _projectsManager
        .productionService
        .updateTask(database: database, taskId: taskId, status: Value(status));

    final written = await writePlan(
      editBases: {
        ('tasks', taskId): {'status': task.status},
      },
      action: write,
    );

    // A status picked since is another write's to let go of.
    if (state.heldStatuses[taskId] == status) {
      emitter(
        written.isWritten && !written.isRead
            ? state.copyWithUnread(taskId: taskId)
            : state.copyWithReleased(taskId: taskId),
      );
    }
  }

  /// Tell whether writing [status] would move [task], which nothing does under a preview.
  bool _isMove(OcptTask task, OcptTaskStatus status) =>
      !modeBloc.state.isPreviewingVersion && (state.heldStatuses[task.id] ?? task.status) != status;

  /// Get the task [taskId] of the plan, or null when it is gone.
  OcptTask? _taskOf(String taskId) =>
      modeBloc.state.plan.tasks.where((task) => task.id == taskId).firstOrNull;
}
