// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';

/// The plan of the production, as the production mode reads it: the milestones that hold the
/// project and the tasks left to do.
class OcptProductionPlan extends Equatable {
  /// The milestones, by date, then name, then id.
  final List<OcptMilestone> milestones;

  /// The tasks, by start date, then deadline, then title, then id.
  final List<OcptTask> tasks;

  /// Class constructor
  const OcptProductionPlan({required this.milestones, required this.tasks});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptProductionPlan(milestones: ${milestones.length}, tasks: ${tasks.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [milestones, tasks];
}
