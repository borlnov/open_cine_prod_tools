// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';

/// The number of days between today and the day a new milestone falls on.
const int _ocptNewMilestoneDelayDays = 30;

/// The bloc of the production mode's sheets: the writes made from them.
///
/// It creates the tasks and the milestones, then has the mode read the plan again and select what
/// was created. A creation that fails leaves the plan and the selection as they were.
class OcptProductionInspectorBloc
    extends AbsOcptViewBloc<OcptProductionInspectorState, OcptProductionState, OcptProductionBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// {@macro open_cine_prod_tools.viewBlocConstructor}
  OcptProductionInspectorBloc({required super.modeBloc, OcptProjectsManager? projectsManager})
    : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
      super(const OcptProductionInspectorState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptProductionTaskCreationRequestedEvent>(_onTaskCreationRequested);
    on<OcptProductionMilestoneCreationRequestedEvent>(_onMilestoneCreationRequested);
  }

  /// Create a task titled `event.title`, running from today, then select it.
  Future<void> _onTaskCreationRequested(
    OcptProductionTaskCreationRequestedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final milestone = modeBloc.state.plan.milestones
        .where((milestone) => milestone.id == event.milestoneId)
        .firstOrNull;
    final dates = ocptNewTaskDates(today: modeBloc.state.today, milestone: milestone);
    final created = await _projectsManager.productionService.createTask(
      database: project.database,
      title: event.title,
      startDate: dates.start,
      deadline: dates.deadline,
      milestoneId: milestone?.id,
    );
    if (created.isError) {
      return;
    }
    final taskId = created.value!;

    await _selectCreated(OcptProductionTaskSelection(taskId));
  }

  /// Create a milestone named `event.name`, a month from today, then select it.
  Future<void> _onMilestoneCreationRequested(
    OcptProductionMilestoneCreationRequestedEvent event,
    Emitter<OcptProductionInspectorState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final created = await _projectsManager.productionService.createMilestone(
      database: project.database,
      name: event.name,
      date: ocptAddDays(modeBloc.state.today, _ocptNewMilestoneDelayDays),
    );
    if (created.isError) {
      return;
    }
    final milestoneId = created.value!;

    await _selectCreated(OcptProductionMilestoneSelection(milestoneId));
  }

  /// Have the plan read again, then [selection] selected.
  Future<void> _selectCreated(OcptProductionSelection selection) async {
    if (!await modeBloc.reload({OcptProductionReloadScope.plan})) {
      return;
    }

    await addToModeAndWait(OcptProductionSelectionCreatedEvent(selection: selection));
  }
}
