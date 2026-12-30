// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// One task of the production, as the production mode reads it.
class OcptTask extends Equatable {
  /// The id of the task.
  final String id;

  /// The title of the task, as typed.
  final String title;

  /// What the task is about.
  final String description;

  /// The calendar day the task starts on.
  final DateTime startDate;

  /// The calendar day the task has to be finished by.
  final DateTime deadline;

  /// Where the task stands.
  final OcptTaskStatus status;

  /// The id of the milestone the task is to be done before, or null when it has none.
  final String? milestoneId;

  /// The ids of the people taking the task on, sorted.
  final List<String> assigneeIds;

  /// Class constructor
  const OcptTask({
    required this.id,
    required this.title,
    required this.description,
    required this.startDate,
    required this.deadline,
    required this.status,
    required this.milestoneId,
    required this.assigneeIds,
  });

  /// Build an [OcptTask] from its stored [row], taken on by [assigneeIds] and to be done before
  /// [milestoneId], which is the milestone the row names as long as it is still there.
  factory OcptTask.fromRow(
    OcptTaskRow row, {
    required String? milestoneId,
    required List<String> assigneeIds,
  }) => OcptTask(
    id: row.id,
    title: row.title,
    description: row.description,
    startDate: row.startDate,
    deadline: row.deadline,
    status: row.status,
    milestoneId: milestoneId,
    assigneeIds: assigneeIds,
  );

  /// Copy this task standing at [status].
  OcptTask copyWithStatus(OcptTaskStatus status) => OcptTask(
    id: id,
    title: title,
    description: description,
    startDate: startDate,
    deadline: deadline,
    status: status,
    milestoneId: milestoneId,
    assigneeIds: assigneeIds,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptTask(id: $id, status: ${status.name}, startDate: $startDate, deadline: $deadline, "
      "milestoneId: $milestoneId, assignees: ${assigneeIds.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    title,
    description,
    startDate,
    deadline,
    status,
    milestoneId,
    assigneeIds,
  ];
}
