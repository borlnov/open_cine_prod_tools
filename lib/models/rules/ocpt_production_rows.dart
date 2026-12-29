// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// One line of the production's plan read from top to bottom: a group heading, or a task of the
/// group above it.
sealed class OcptProductionRow extends Equatable {
  /// Class constructor
  const OcptProductionRow();
}

/// The heading of the tasks of one milestone, or of the tasks that have none.
class OcptProductionMilestoneRow extends OcptProductionRow {
  /// The milestone, or null for the group of the tasks that have none.
  final OcptMilestone? milestone;

  /// How many of [tasks] are finished.
  final int doneCount;

  /// Whether the rows of the group's tasks are left out.
  final bool isCollapsed;

  /// The tasks of the group the filter keeps, folded or not, in the order of the plan.
  final List<OcptTask> tasks;

  /// Get how many tasks the group shows, folded or not.
  int get taskCount => tasks.length;

  /// Class constructor
  const OcptProductionMilestoneRow({
    required this.milestone,
    required this.doneCount,
    required this.isCollapsed,
    required this.tasks,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [milestone, doneCount, isCollapsed, tasks];
}

/// The row of one task.
class OcptProductionTaskRow extends OcptProductionRow {
  /// The task.
  final OcptTask task;

  /// The milestone the task is under, or null when it has none.
  final OcptMilestone? milestone;

  /// Class constructor
  const OcptProductionTaskRow({required this.task, required this.milestone});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [task, milestone];
}

/// Get the rows of [plan] under [filter]: each milestone by date with its tasks under it, then the
/// tasks without a milestone, a group left out when it has none.
///
/// A task naming a milestone the plan does not hold reads as one without a milestone. The tasks of
/// a group named by [collapsedMilestoneIds], null naming the group of none, have no row of their
/// own.
List<OcptProductionRow> ocptProductionRows({
  required OcptProductionPlan plan,
  required OcptProductionPersonFilter filter,
  required Set<String?> collapsedMilestoneIds,
}) {
  final milestoneIds = {for (final milestone in plan.milestones) milestone.id};
  final tasksByMilestone = <String?, List<OcptTask>>{};
  for (final task in plan.tasks) {
    if (filter.matches(task)) {
      final milestoneId = milestoneIds.contains(task.milestoneId) ? task.milestoneId : null;
      tasksByMilestone.putIfAbsent(milestoneId, () => []).add(task);
    }
  }

  final rows = <OcptProductionRow>[];
  for (final milestone in [...plan.milestones, null]) {
    final tasks = tasksByMilestone[milestone?.id] ?? const <OcptTask>[];
    if (milestone == null && tasks.isEmpty) {
      continue;
    }

    final isCollapsed = collapsedMilestoneIds.contains(milestone?.id);
    rows.add(
      OcptProductionMilestoneRow(
        milestone: milestone,
        doneCount: tasks.where((task) => task.status == OcptTaskStatus.done).length,
        isCollapsed: isCollapsed,
        tasks: tasks,
      ),
    );
    if (!isCollapsed) {
      rows.addAll(tasks.map((task) => OcptProductionTaskRow(task: task, milestone: milestone)));
    }
  }

  return rows;
}

/// Get the tasks of [plan] under [filter] by status, every status named: by deadline, the closest
/// first, except the finished ones, the latest first.
Map<OcptTaskStatus, List<OcptTask>> ocptProductionBoard({
  required OcptProductionPlan plan,
  required OcptProductionPersonFilter filter,
}) => {
  for (final status in OcptTaskStatus.values)
    status: [
      for (final task in plan.tasks)
        if (task.status == status && filter.matches(task)) task,
    ]..sort(status == OcptTaskStatus.done ? _compareLatestFirst : _compareClosestFirst),
};

/// Compare two tasks by deadline, then title, then id.
int _compareClosestFirst(OcptTask a, OcptTask b) {
  final byDeadline = a.deadline.compareTo(b.deadline);
  return byDeadline != 0 ? byDeadline : _compareNames(a, b);
}

/// Compare two tasks by deadline, the latest first, then title, then id.
int _compareLatestFirst(OcptTask a, OcptTask b) {
  final byDeadline = b.deadline.compareTo(a.deadline);
  return byDeadline != 0 ? byDeadline : _compareNames(a, b);
}

/// Compare two tasks by title, then id.
int _compareNames(OcptTask a, OcptTask b) {
  final byTitle = a.title.compareTo(b.title);
  return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
}
