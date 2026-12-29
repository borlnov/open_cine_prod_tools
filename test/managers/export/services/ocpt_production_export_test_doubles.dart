// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_xlsx_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_xlsx_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Every word of the workbook, recognisable.
const productionXlsxLabels = OcptProductionXlsxLabels(
  sheetName: "Tasks",
  headers: {
    OcptProductionXlsxColumn.milestone: "Milestone",
    OcptProductionXlsxColumn.task: "Task",
    OcptProductionXlsxColumn.start: "Start",
    OcptProductionXlsxColumn.deadline: "Deadline",
    OcptProductionXlsxColumn.status: "Status",
    OcptProductionXlsxColumn.people: "People",
  },
  noMilestone: "No milestone",
  unnamedTask: "Untitled",
  unnamedMilestone: "Unnamed",
  unnamedPerson: "Nobody",
  statuses: {
    OcptTaskStatus.toDo: "To do",
    OcptTaskStatus.inProgress: "In progress",
    OcptTaskStatus.done: "Done",
  },
  fileNameSuffix: "tasks",
);

/// Every word of the timeline, recognisable.
OcptProductionTimelineLabels buildTimelineLabels({String? personName}) =>
    OcptProductionTimelineLabels(
      documentTitle: "Production timeline",
      personName: personName,
      asOf: "as of 12 April 2026",
      taskHeader: "Task",
      statusHeader: "Status",
      noMilestone: "No milestone",
      unnamedTask: "Untitled",
      unnamedMilestone: "Unnamed",
      statuses: productionXlsxLabels.statuses,
      late: "Late",
      afterMilestone: "After milestone",
      legendShooting: "Shooting",
      legendMilestone: "Milestone",
      legendToday: "Today",
      emptyNote: "No task to show.",
      fileNameSuffix: "timeline",
      monthLabel: (day) => "${day.month}/${day.year}",
      dateLabel: (day) => "${day.day}/${day.month}",
    );

/// Build a task titled [title] from [start] to [deadline].
OcptTask buildTask(
  String id, {
  String title = "Scout",
  DateTime? start,
  DateTime? deadline,
  OcptTaskStatus status = OcptTaskStatus.toDo,
  String? milestoneId,
  List<String> assigneeIds = const [],
}) => OcptTask(
  id: id,
  title: title,
  description: "",
  startDate: start ?? DateTime(2026, 4),
  deadline: deadline ?? DateTime(2026, 4, 10),
  status: status,
  milestoneId: milestoneId,
  assigneeIds: assigneeIds,
);

/// Build a milestone named [name] on [date].
OcptMilestone buildMilestone(String id, {String name = "Shoot", DateTime? date}) =>
    OcptMilestone(id: id, name: name, date: date ?? DateTime(2026, 4, 15), description: "");
