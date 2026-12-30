// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_drag.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/mixin_ocpt_production_plan_writes.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_state.dart';

/// The bloc of the production mode's timeline: the folded groups, the gesture in progress, and the
/// writes of the bars and milestones moved.
///
/// A gesture is a preview held in the state: nothing is written until it is dropped, once, and the
/// bar stays where it was dropped until the plan is read again. A gesture is given up, without a
/// write, when its row goes away or a version is previewed. The keyboard writes each step at once.
class OcptProductionTimelineBloc
    extends AbsOcptViewBloc<OcptProductionTimelineState, OcptProductionState, OcptProductionBloc>
    with MixinOcptProductionPlanWrites<OcptProductionTimelineState> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// Get the manager used to access the project currently open.
  @override
  OcptProjectsManager get projectsManager => _projectsManager;

  /// {@macro open_cine_prod_tools.viewBlocConstructor}
  OcptProductionTimelineBloc({required super.modeBloc, OcptProjectsManager? projectsManager})
    : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
      super(const OcptProductionTimelineState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptProductionFoldToggledEvent>(_onFoldToggled);
    on<OcptProductionDragStartedEvent>(_onDragStarted);
    on<OcptProductionDragMovedEvent>(_onDragMoved);
    on<OcptProductionDragDroppedEvent>(_onDragDropped);
    on<OcptProductionDragCancelledEvent>(_onDragCancelled);
    on<OcptProductionNudgedEvent>(_onNudged);
    on<OcptProductionPlaceLeftEvent>(_onPlaceLeft);
  }

  /// Drop what the plan no longer holds, unfold the group of a task to bring into view, and take a
  /// selection made on the board as answered, so that coming back moves nothing for it.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptProductionState> event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async {
    final plan = modeBloc.state.plan;
    final rowIds = {
      for (final task in plan.tasks) task.id,
      for (final milestone in plan.milestones) milestone.id,
    };
    var drag = state.drag;
    if (modeBloc.state.isPreviewingVersion || (drag != null && !rowIds.contains(drag.rowId))) {
      drag = null;
    }

    final unread = event.hasReloaded ? state.unreadRowIds : const <String>{};
    final heldDates = {...state.heldDates}
      ..removeWhere((rowId, _) => !rowIds.contains(rowId) || unread.contains(rowId));

    var collapsed = state.collapsedMilestoneIds;
    final selection = event.modeState.selection;
    if (event.hasSelectionMoved &&
        event.modeState.selectionCause.bringsIntoView &&
        selection is OcptProductionTaskSelection) {
      collapsed = {...collapsed}..remove(_groupOf(plan, selection.id));
    }

    emitter(
      state.copyWithModeChange(
        drag: drag,
        heldDates: heldDates,
        unreadRowIds: {...state.unreadRowIds}..removeAll(unread),
        collapsedMilestoneIds: collapsed,
        answeredSelectionEpoch:
            event.hasSelectionMoved && event.modeState.view == OcptProductionView.board
            ? event.modeState.selectionEpoch
            : state.answeredSelectionEpoch,
      ),
    );
  }

  /// Get the id of the group the task [taskId] is under, null for the group of none.
  String? _groupOf(OcptProductionPlan plan, String taskId) {
    final milestoneId = plan.tasks.where((task) => task.id == taskId).firstOrNull?.milestoneId;
    return plan.milestones.any((milestone) => milestone.id == milestoneId) ? milestoneId : null;
  }

  /// Keep where the view was left.
  Future<void> _onPlaceLeft(
    OcptProductionPlaceLeftEvent event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async =>
      emitter(state.copyWithPlaceLeft(place: event.place, epoch: event.answeredSelectionEpoch));

  /// Fold or unfold a group.
  Future<void> _onFoldToggled(
    OcptProductionFoldToggledEvent event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async => emitter(state.copyWithFoldToggled(milestoneId: event.milestoneId));

  /// Take hold of a row, unless one is held already, a version is previewed or the row is gone.
  Future<void> _onDragStarted(
    OcptProductionDragStartedEvent event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async {
    final stored = _storedDatesOf(event.rowId, isMilestone: event.isMilestone);
    if (state.drag != null || modeBloc.state.isPreviewingVersion || stored == null) {
      return;
    }

    final origin = _shown(stored);
    emitter(
      state.copyWithDrag(
        drag: OcptProductionDrag(
          rowId: event.rowId,
          isMilestone: event.isMilestone,
          handle: event.handle,
          stored: stored,
          origin: origin,
          dates: origin,
        ),
      ),
    );
  }

  /// Move what is held.
  Future<void> _onDragMoved(
    OcptProductionDragMovedEvent event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async {
    final drag = state.drag;
    if (drag != null && drag.rowId == event.rowId) {
      emitter(
        state.copyWithDrag(
          drag: drag.copyWithDates(ocptDraggedDates(drag.origin, drag.handle, event.days)),
        ),
      );
    }
  }

  /// Write where what is held was dropped, unless it is where it was taken.
  Future<void> _onDragDropped(
    OcptProductionDragDroppedEvent event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async {
    final drag = state.drag;
    if (drag == null || drag.rowId != event.rowId) {
      return;
    }

    if (drag.dates == drag.origin) {
      emitter(state.copyWithoutDrag());
      return;
    }

    await _write(drag.rowId, drag.isMilestone, drag.stored, drag.dates, emitter);
  }

  /// Give up the gesture in progress.
  Future<void> _onDragCancelled(
    OcptProductionDragCancelledEvent event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async {
    if (state.drag?.rowId == event.rowId) {
      emitter(state.copyWithoutDrag());
    }
  }

  /// Move a row by the keyboard, from where it shows, and write it.
  Future<void> _onNudged(
    OcptProductionNudgedEvent event,
    Emitter<OcptProductionTimelineState> emitter,
  ) async {
    final stored = _storedDatesOf(event.rowId, isMilestone: event.isMilestone);
    if (modeBloc.state.isPreviewingVersion || state.drag != null || stored == null) {
      return;
    }

    final shown = _shown(stored);
    final dates = ocptDraggedDates(shown, event.handle, event.days);
    if (dates != shown) {
      await _write(event.rowId, event.isMilestone, stored, dates, emitter);
    }
  }

  /// Hold [dates] on the row [rowId], write them in one go, then let go of them once the plan is
  /// read again, or at once when the write failed.
  Future<void> _write(
    String rowId,
    bool isMilestone,
    OcptTaskDates from,
    OcptTaskDates dates,
    Emitter<OcptProductionTimelineState> emitter,
  ) async {
    emitter(state.copyWithDropped(rowId: rowId, dates: dates));

    final service = _projectsManager.productionService;
    final written = await writePlan(
      editBases: {
        if (isMilestone)
          ('milestones', rowId): {'date': from.deadline.millisecondsSinceEpoch}
        else
          ('tasks', rowId): {
            'startDate': from.start.millisecondsSinceEpoch,
            'deadline': from.deadline.millisecondsSinceEpoch,
          },
      },
      action: (database) async => isMilestone
          ? await service.updateMilestone(
              database: database,
              milestoneId: rowId,
              date: Value(dates.deadline),
            )
          : await service.updateTask(
              database: database,
              taskId: rowId,
              startDate: Value(dates.start),
              deadline: Value(dates.deadline),
            ),
    );

    // Dates dropped since are another write's to let go of.
    if (state.heldDates[rowId] == dates) {
      emitter(
        written.isWritten && !written.isRead
            ? state.copyWithUnread(rowId: rowId)
            : state.copyWithReleased(rowId: rowId),
      );
    }
  }

  /// Get the dates the row [rowId] stands on, or null when it is gone: those dropped and not read
  /// back yet, which the file already holds or is about to, otherwise the plan's.
  OcptTaskDates? _storedDatesOf(String rowId, {required bool isMilestone}) =>
      state.heldDates[rowId] ?? _datesOf(rowId, isMilestone: isMilestone);

  /// Get the dates the plan holds for the row [rowId], or null when it is gone.
  OcptTaskDates? _datesOf(String rowId, {required bool isMilestone}) {
    final plan = modeBloc.state.plan;
    if (isMilestone) {
      final date = plan.milestones.where((milestone) => milestone.id == rowId).firstOrNull?.date;
      return date == null ? null : (start: date, deadline: date);
    }

    final task = plan.tasks.where((task) => task.id == rowId).firstOrNull;
    return task == null ? null : (start: task.startDate, deadline: task.deadline);
  }

  /// Get [dates] as a bar shows them, the start never after the deadline.
  OcptTaskDates _shown(OcptTaskDates dates) => (
    start: dates.start.isAfter(dates.deadline) ? dates.deadline : dates.start,
    deadline: dates.deadline,
  );
}
