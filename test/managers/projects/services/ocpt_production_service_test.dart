// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_production_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of [OcptProductionService].
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> testDeviceId() async => "test-device";
  final service = OcptProductionService(logger: const SilentLogger(), deviceId: testDeviceId);

  late OcptProjectDatabase database;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    for (final id in ["person-1", "person-2"]) {
      await database.into(database.ocptPeopleTable).insert(OcptPeopleTableCompanion.insert(id: id));
    }
  });

  tearDown(() async {
    await database.close();
  });

  /// Load the plan of [database].
  Future<OcptProductionPlan> load() => service.loadPlan(database: database).valueOrFail;

  /// Create a task titled [title], from [start] to [deadline].
  Future<String> createTask({
    String title = "Task",
    DateTime? start,
    DateTime? deadline,
    String? milestoneId,
  }) => service
      .createTask(
        database: database,
        title: title,
        startDate: start ?? DateTime(2026, 4),
        deadline: deadline ?? DateTime(2026, 4, 12),
        milestoneId: milestoneId,
      )
      .valueOrFail;

  /// Create a milestone named [name] on [date].
  Future<String> createMilestone({String name = "Milestone", DateTime? date}) => service
      .createMilestone(database: database, name: name, date: date ?? DateTime(2026, 5))
      .valueOrFail;

  /// Put [personId] on [taskId].
  Future<void> assign(String taskId, String personId) =>
      service.assignPerson(database: database, taskId: taskId, personId: personId).okOrFail;

  test("an empty project has an empty plan", () async {
    expect(await load(), const OcptProductionPlan(milestones: [], tasks: []));
  });

  test("the milestones come by date, then name", () async {
    final late = await createMilestone(name: "A", date: DateTime(2026, 6));
    final second = await createMilestone(name: "B", date: DateTime(2026, 5));
    final first = await createMilestone(name: "A", date: DateTime(2026, 5));

    expect([for (final m in (await load()).milestones) m.id], [first, second, late]);
  });

  test("the tasks come by start, then deadline, then title", () async {
    final late = await createTask(title: "A", start: DateTime(2026, 4, 2));
    final longer = await createTask(title: "A", deadline: DateTime(2026, 4, 20));
    final second = await createTask(title: "B");
    final first = await createTask(title: "A");

    expect([for (final t in (await load()).tasks) t.id], [first, second, longer, late]);
  });

  test("a task is created to be started, and reads with who takes it on", () async {
    final milestoneId = await createMilestone();
    final taskId = await createTask(milestoneId: milestoneId);
    await assign(taskId, "person-2");
    await assign(taskId, "person-1");

    final task = (await load()).tasks.single;

    expect(task.status, OcptTaskStatus.toDo);
    expect(task.milestoneId, milestoneId);
    expect(task.assigneeIds, ["person-1", "person-2"]);
  });

  test("a task and a milestone are updated, only in what is passed", () async {
    final milestoneId = await createMilestone(name: "Casting");
    final taskId = await createTask(title: "Room");

    await service
        .updateMilestone(
          database: database,
          milestoneId: milestoneId,
          date: Value(DateTime(2026, 7)),
          description: const Value("Every part"),
        )
        .okOrFail;
    await service
        .updateTask(
          database: database,
          taskId: taskId,
          status: const Value(OcptTaskStatus.done),
          milestoneId: Value(milestoneId),
        )
        .okOrFail;

    final plan = await load();
    expect(plan.milestones.single.name, "Casting");
    expect(plan.milestones.single.date, DateTime(2026, 7));
    expect(plan.milestones.single.description, "Every part");
    expect(plan.tasks.single.title, "Room");
    expect(plan.tasks.single.status, OcptTaskStatus.done);
    expect(plan.tasks.single.milestoneId, milestoneId);
  });

  test("putting somebody on, off and on again keeps one row", () async {
    final taskId = await createTask();
    await assign(taskId, "person-1");
    await service.unassignPerson(database: database, taskId: taskId, personId: "person-1").okOrFail;

    expect((await load()).tasks.single.assigneeIds, isEmpty);

    await assign(taskId, "person-1");

    final rows = await database.select(database.ocptTaskAssigneesTable).get();
    expect(rows, hasLength(1));
    expect(rows.single.isDeleted, isFalse);
  });

  test("somebody deleted is left out of the assignees, and is not put on a task", () async {
    final taskId = await createTask();
    await assign(taskId, "person-1");
    await database
        .update(database.ocptPeopleTable)
        .write(const OcptPeopleTableCompanion(isDeleted: Value(true)));

    expect((await load()).tasks.single.assigneeIds, isEmpty);
    await assign(taskId, "person-2");
    expect(await database.select(database.ocptTaskAssigneesTable).get(), hasLength(1));
  });

  test(
    "deleting a milestone writes its row alone, and its tasks have none until it is back",
    () async {
      final milestoneId = await createMilestone();
      await createTask(milestoneId: milestoneId);
      final tasksBefore = await database.select(database.ocptTasksTable).get();

      await service.deleteMilestone(database: database, milestoneId: milestoneId).okOrFail;

      expect(await database.select(database.ocptTasksTable).get(), tasksBefore);
      final plan = await load();
      expect(plan.milestones, isEmpty);
      expect(plan.tasks.single.milestoneId, isNull);

      await database
          .update(database.ocptMilestonesTable)
          .write(const OcptMilestonesTableCompanion(isDeleted: Value(false)));

      expect((await load()).tasks.single.milestoneId, milestoneId);
    },
  );

  test("deleting a task takes back who was on it", () async {
    final taskId = await createTask();
    final otherId = await createTask();
    await assign(taskId, "person-1");
    await assign(otherId, "person-1");

    await service.deleteTask(database: database, taskId: taskId).okOrFail;

    expect([for (final t in (await load()).tasks) t.id], [otherId]);
    final rows = await database.select(database.ocptTaskAssigneesTable).get();
    expect({for (final row in rows) row.taskId: row.isDeleted}, {taskId: true, otherId: false});
  });

  test("a write is stamped", () async {
    final taskId = await createTask();
    await assign(taskId, "person-1");

    final stamps = [
      for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
        "${stamp.targetTableName}/${stamp.columnName}",
    ];
    expect(stamps, containsAll(["tasks/title", "task_assignees/isDeleted"]));
  });
}
