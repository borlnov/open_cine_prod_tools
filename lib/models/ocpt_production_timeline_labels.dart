// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Every word and date format the production timeline PDF holds, resolved by the mode.
class OcptProductionTimelineLabels {
  /// The name of the document.
  final String documentTitle;

  /// The name of the person the document is limited to, or null for everyone.
  final String? personName;

  /// The day the document tells the plan as of, in words.
  final String asOf;

  /// The heading of the column of names.
  final String taskHeader;

  /// The heading of the column of statuses.
  final String statusHeader;

  /// The name of the group of the tasks that have no milestone.
  final String noMilestone;

  /// What stands for the title of a task that has none.
  final String unnamedTask;

  /// What stands for the name of a milestone that has none.
  final String unnamedMilestone;

  /// The word of each status.
  final Map<OcptTaskStatus, String> statuses;

  /// The word marking a late task.
  final String late;

  /// The words marking a task due after its milestone.
  final String afterMilestone;

  /// The legend of the shooting days.
  final String legendShooting;

  /// The legend of the milestones.
  final String legendMilestone;

  /// The legend of the line of today.
  final String legendToday;

  /// What a document with nothing to show says.
  final String emptyNote;

  /// The word telling the file apart from the app's other documents.
  final String fileNameSuffix;

  /// Get the month of a day with its year, short.
  final String Function(DateTime day) monthLabel;

  /// Get a day, short.
  final String Function(DateTime day) dateLabel;

  /// Class constructor
  const OcptProductionTimelineLabels({
    required this.documentTitle,
    required this.personName,
    required this.asOf,
    required this.taskHeader,
    required this.statusHeader,
    required this.noMilestone,
    required this.unnamedTask,
    required this.unnamedMilestone,
    required this.statuses,
    required this.late,
    required this.afterMilestone,
    required this.legendShooting,
    required this.legendMilestone,
    required this.legendToday,
    required this.emptyNote,
    required this.fileNameSuffix,
    required this.monthLabel,
    required this.dateLabel,
  });
}
