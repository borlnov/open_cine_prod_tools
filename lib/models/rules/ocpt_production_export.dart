// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_production_export_options.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Get the part of [plan] an export under [options] holds.
///
/// Every milestone stays when everyone's tasks are exported, even one left without a task; limited
/// to one person, only the milestones holding one of their tasks do.
OcptProductionPlan ocptProductionPlanToExport(
  OcptProductionPlan plan,
  OcptProductionExportOptions options,
) {
  final personId = options.personId;
  final tasks = [
    for (final task in plan.tasks)
      if ((personId == null || task.assigneeIds.contains(personId)) &&
          (options.includeDone || task.status != OcptTaskStatus.done))
        task,
  ];
  if (personId == null) {
    return OcptProductionPlan(milestones: plan.milestones, tasks: tasks);
  }

  final milestoneIds = {for (final task in tasks) task.milestoneId};
  return OcptProductionPlan(
    milestones: [
      for (final milestone in plan.milestones)
        if (milestoneIds.contains(milestone.id)) milestone,
    ],
    tasks: tasks,
  );
}
