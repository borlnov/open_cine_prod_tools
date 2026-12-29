// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Build a task taken on by [assigneeIds].
OcptTask _task(List<String> assigneeIds) => OcptTask(
  id: "task",
  title: "Task",
  description: "",
  startDate: DateTime(2026, 4),
  deadline: DateTime(2026, 4, 2),
  status: OcptTaskStatus.toDo,
  milestoneId: null,
  assigneeIds: assigneeIds,
);

/// Run the tests of the person filter of the production mode.
void main() {
  test("everyone keeps every task", () {
    expect(const OcptProductionEveryoneFilter().matches(_task(const [])), isTrue);
    expect(const OcptProductionEveryoneFilter().matches(_task(const ["p1"])), isTrue);
  });

  test("unassigned keeps the tasks nobody takes on", () {
    expect(const OcptProductionUnassignedFilter().matches(_task(const [])), isTrue);
    expect(const OcptProductionUnassignedFilter().matches(_task(const ["p1"])), isFalse);
  });

  test("a person keeps their tasks", () {
    const filter = OcptProductionAssigneeFilter("p2");

    expect(filter.matches(_task(const ["p1", "p2"])), isTrue);
    expect(filter.matches(_task(const ["p1"])), isFalse);
    expect(filter, const OcptProductionAssigneeFilter("p2"));
  });
}
