// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Build the task [id] due on [deadline], under [milestoneId].
OcptTask _task(
  String id, {
  String? milestoneId,
  DateTime? deadline,
  OcptTaskStatus status = OcptTaskStatus.toDo,
  List<String> assigneeIds = const [],
}) => OcptTask(
  id: id,
  title: id,
  description: "",
  startDate: DateTime(2026, 4),
  deadline: deadline ?? DateTime(2026, 4, 12),
  status: status,
  milestoneId: milestoneId,
  assigneeIds: assigneeIds,
);

/// Build the milestone [id] on the [day] of May 2026.
OcptMilestone _milestone(String id, int day) =>
    OcptMilestone(id: id, name: id, date: DateTime(2026, 5, day), description: "");

/// Describe [rows] in a word each.
List<String> _words(List<OcptProductionRow> rows) => [
  for (final row in rows)
    switch (row) {
      OcptProductionMilestoneRow(:final milestone, :final doneCount, :final taskCount) =>
        "${milestone?.id ?? "none"} $doneCount/$taskCount",
      OcptProductionTaskRow(:final task) => task.id,
    },
];

/// Run the tests of the production's rows and board.
void main() {
  final plan = OcptProductionPlan(
    milestones: [_milestone("m1", 1), _milestone("m2", 2)],
    tasks: [
      _task("a", milestoneId: "m2", status: OcptTaskStatus.done, assigneeIds: const ["p1"]),
      _task("b", milestoneId: "m1"),
      _task("c"),
      _task("d", milestoneId: "gone"),
    ],
  );

  List<OcptProductionRow> rows({
    OcptProductionPersonFilter filter = const OcptProductionEveryoneFilter(),
    Set<String?> collapsed = const {},
  }) => ocptProductionRows(plan: plan, filter: filter, collapsedMilestoneIds: collapsed);

  test("milestones come by date, the tasks of none last", () {
    expect(_words(rows()), ["m1 0/1", "b", "m2 1/1", "a", "none 0/2", "c", "d"]);
  });

  test("a task whose milestone is gone reads under no milestone", () {
    final row = rows().whereType<OcptProductionTaskRow>().last;

    expect(row.task.id, "d");
    expect(row.milestone, isNull);
  });

  test("a folded group keeps its tasks and hides their rows", () {
    final folded = rows(collapsed: {"m1", null});

    expect(_words(folded), ["m1 0/1", "m2 1/1", "a", "none 0/2"]);
    final first = folded.first as OcptProductionMilestoneRow;
    expect(first.isCollapsed, isTrue);
    expect([for (final task in first.tasks) task.id], ["b"]);
  });

  test("a filter keeps every milestone and drops the empty group of none", () {
    final filtered = rows(filter: const OcptProductionAssigneeFilter("p1"));

    expect(_words(filtered), ["m1 0/0", "m2 1/1", "a"]);
  });

  test("the board sorts by deadline, the finished ones latest first", () {
    final board = ocptProductionBoard(
      plan: OcptProductionPlan(
        milestones: const [],
        tasks: [
          _task("late", deadline: DateTime(2026, 4, 20)),
          _task("soon", deadline: DateTime(2026, 4, 2)),
          _task("old", deadline: DateTime(2026, 4, 3), status: OcptTaskStatus.done),
          _task("new", deadline: DateTime(2026, 4, 9), status: OcptTaskStatus.done),
        ],
      ),
      filter: const OcptProductionEveryoneFilter(),
    );

    expect(board.keys, OcptTaskStatus.values);
    expect([for (final task in board[OcptTaskStatus.toDo]!) task.id], ["soon", "late"]);
    expect(board[OcptTaskStatus.inProgress], isEmpty);
    expect([for (final task in board[OcptTaskStatus.done]!) task.id], ["new", "old"]);
  });

  test("the board is filtered too", () {
    final board = ocptProductionBoard(plan: plan, filter: const OcptProductionUnassignedFilter());

    expect([for (final task in board[OcptTaskStatus.toDo]!) task.id], ["b", "c", "d"]);
    expect(board[OcptTaskStatus.done], isEmpty);
  });
}
