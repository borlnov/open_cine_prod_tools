// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:uuid/uuid.dart';

/// CRUD over the production's plan: the `milestones`, the `tasks` and the `task_assignees` saying
/// who takes each task on.
///
/// {@macro open_cine_prod_tools.tombstones}
///
/// The plan belongs to the whole project, never to one episode, and its order comes from the dates,
/// so no row carries a `sortKey`.
class OcptProductionService extends AbsOcptService {
  /// {@macro open_cine_prod_tools.serviceDeviceIdGetter}
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptProductionService({required super.logger, required this.deviceId});

  /// Load the plan of [database]: the live milestones and tasks, each task with the people taking
  /// it on.
  ///
  /// A person who has been deleted is left out of the assignees, and a task whose milestone has
  /// been deleted reads as one with no milestone, without the row forgetting it.
  @useResult
  Future<OcptDatabaseResult<OcptProductionPlan>> loadPlan({
    required OcptProjectDatabase database,
  }) => guardResult("loadPlan", () async {
    final milestoneRows = await (database.select(
      database.ocptMilestonesTable,
    )..where((table) => table.isDeleted.not())).get();
    final taskRows = await (database.select(
      database.ocptTasksTable,
    )..where((table) => table.isDeleted.not())).get();
    final assigneeRows = await (database.select(
      database.ocptTaskAssigneesTable,
    )..where((table) => table.isDeleted.not())).get();
    final personIds = {
      for (final row in await (database.select(
        database.ocptPeopleTable,
      )..where((table) => table.isDeleted.not())).get())
        row.id,
    };

    final milestones = [for (final row in milestoneRows) OcptMilestone.fromRow(row)]
      ..sort(_compareMilestones);
    final milestoneIds = {for (final milestone in milestones) milestone.id};

    final assigneesByTask = <String, List<String>>{};
    for (final row in assigneeRows) {
      if (personIds.contains(row.personId)) {
        assigneesByTask.putIfAbsent(row.taskId, () => []).add(row.personId);
      }
    }

    final tasks = [
      for (final row in taskRows)
        OcptTask.fromRow(
          row,
          milestoneId: milestoneIds.contains(row.milestoneId) ? row.milestoneId : null,
          assigneeIds: (assigneesByTask[row.id] ?? [])..sort(),
        ),
    ]..sort(_compareTasks);

    return OcptProductionPlan(milestones: milestones, tasks: tasks);
  });

  /// Create a milestone on [date] and return its freshly generated id.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> createMilestone({
    required OcptProjectDatabase database,
    required DateTime date,
    String name = "",
    String description = "",
  }) => guardResult("createMilestone", () async {
    if (database.refusesUserWrite("createMilestone")) {
      return null;
    }

    final id = const Uuid().v4();

    await _stamped(
      database,
      (stamps) => OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptMilestonesTable,
        rowId: id,
        current: null,
        next: OcptMilestoneRow(
          id: id,
          name: name,
          date: date,
          description: description,
          isDeleted: false,
        ),
        stamps: stamps,
      ),
    );

    return id;
  });

  /// Create a task running from [startDate] to [deadline], to be started, and return its freshly
  /// generated id.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> createTask({
    required OcptProjectDatabase database,
    required DateTime startDate,
    required DateTime deadline,
    String title = "",
    String? milestoneId,
  }) => guardResult("createTask", () async {
    if (database.refusesUserWrite("createTask")) {
      return null;
    }

    final id = const Uuid().v4();

    await _stamped(
      database,
      (stamps) => OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTasksTable,
        rowId: id,
        current: null,
        next: OcptTaskRow(
          id: id,
          title: title,
          description: "",
          startDate: startDate,
          deadline: deadline,
          status: OcptTaskStatus.toDo,
          milestoneId: milestoneId,
          isDeleted: false,
        ),
        stamps: stamps,
      ),
    );

    return id;
  });

  /// Update the fields of the live milestone [milestoneId] that are passed as something other than
  /// [Value.absent].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateMilestone({
    required OcptProjectDatabase database,
    required String milestoneId,
    Value<String> name = const Value.absent(),
    Value<DateTime> date = const Value.absent(),
    Value<String> description = const Value.absent(),
  }) => guardOutcome("updateMilestone", () async {
    if (database.refusesUserWrite("updateMilestone")) {
      return;
    }

    await _stamped(database, (stamps) async {
      final current = await _liveMilestoneOrNull(database: database, milestoneId: milestoneId);
      if (current == null) {
        return;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptMilestonesTable,
        rowId: milestoneId,
        current: current,
        next: current.copyWithCompanion(
          OcptMilestonesTableCompanion(name: name, date: date, description: description),
        ),
        stamps: stamps,
      );
    });
  });

  /// Update the fields of the live task [taskId] that are passed as something other than
  /// [Value.absent].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateTask({
    required OcptProjectDatabase database,
    required String taskId,
    Value<String> title = const Value.absent(),
    Value<String> description = const Value.absent(),
    Value<DateTime> startDate = const Value.absent(),
    Value<DateTime> deadline = const Value.absent(),
    Value<OcptTaskStatus> status = const Value.absent(),
    Value<String?> milestoneId = const Value.absent(),
  }) => guardOutcome("updateTask", () async {
    if (database.refusesUserWrite("updateTask")) {
      return;
    }

    await _stamped(database, (stamps) async {
      final current = await _liveTaskOrNull(database: database, taskId: taskId);
      if (current == null) {
        return;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTasksTable,
        rowId: taskId,
        current: current,
        next: current.copyWithCompanion(
          OcptTasksTableCompanion(
            title: title,
            description: description,
            startDate: startDate,
            deadline: deadline,
            status: status,
            milestoneId: milestoneId,
          ),
        ),
        stamps: stamps,
      );
    });
  });

  /// Put [personId] on the task [taskId].
  ///
  /// The row's id is deterministic in the pair, so putting back somebody who was taken off revives
  /// their row, and two replicas putting the same person on the same task write the same one.
  /// Nothing is written when the task or the person is no longer there.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> assignPerson({
    required OcptProjectDatabase database,
    required String taskId,
    required String personId,
  }) => guardOutcome("assignPerson", () async {
    if (database.refusesUserWrite("assignPerson")) {
      return;
    }

    await _stamped(database, (stamps) async {
      final task = await _liveTaskOrNull(database: database, taskId: taskId);
      final person = await (database.select(
        database.ocptPeopleTable,
      )..where((table) => table.id.equals(personId) & table.isDeleted.not())).getSingleOrNull();
      if (task == null || person == null) {
        return;
      }

      final id = ocptDeterministicLinkId(
        tableName: database.ocptTaskAssigneesTable.actualTableName,
        parentIds: [taskId, personId],
      );
      final current = await (database.select(
        database.ocptTaskAssigneesTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTaskAssigneesTable,
        rowId: id,
        current: current,
        next: OcptTaskAssigneeRow(id: id, taskId: taskId, personId: personId, isDeleted: false),
        stamps: stamps,
      );
    });
  });

  /// Take [personId] off the task [taskId].
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> unassignPerson({
    required OcptProjectDatabase database,
    required String taskId,
    required String personId,
  }) => guardOutcome("unassignPerson", () async {
    if (database.refusesUserWrite("unassignPerson")) {
      return;
    }

    await _stamped(database, (stamps) async {
      final rows =
          await (database.select(database.ocptTaskAssigneesTable)..where(
                (table) =>
                    table.taskId.equals(taskId) &
                    table.personId.equals(personId) &
                    table.isDeleted.not(),
              ))
              .get();
      await _tombstoneAssignments(database: database, rows: rows, stamps: stamps);
    });
  });

  /// Tombstone the milestone [milestoneId].
  ///
  /// Its tasks are left alone: they read as tasks with no milestone while it is gone, and find it
  /// again should it come back.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deleteMilestone({
    required OcptProjectDatabase database,
    required String milestoneId,
  }) => guardOutcome("deleteMilestone", () async {
    if (database.refusesUserWrite("deleteMilestone")) {
      return;
    }

    await _stamped(database, (stamps) async {
      final current = await _liveMilestoneOrNull(database: database, milestoneId: milestoneId);
      if (current == null) {
        return;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptMilestonesTable,
        rowId: milestoneId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
    });
  });

  /// Tombstone the task [taskId] and who takes it on.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deleteTask({
    required OcptProjectDatabase database,
    required String taskId,
  }) => guardOutcome("deleteTask", () async {
    if (database.refusesUserWrite("deleteTask")) {
      return;
    }

    await _stamped(database, (stamps) async {
      final current = await _liveTaskOrNull(database: database, taskId: taskId);
      if (current == null) {
        return;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTasksTable,
        rowId: taskId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );

      final rows = await (database.select(
        database.ocptTaskAssigneesTable,
      )..where((table) => table.taskId.equals(taskId) & table.isDeleted.not())).get();
      await _tombstoneAssignments(database: database, rows: rows, stamps: stamps);
    });
  });

  /// Run [write] in one transaction of [database], then save the stamps it gathered.
  Future<void> _stamped(
    OcptProjectDatabase database,
    Future<void> Function(OcptRowStampService stamps) write,
  ) => database.transaction(() async {
    final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
    await write(stamps);
    await stamps.flush(database);
  });

  /// Tombstone the assignments [rows] of [database].
  Future<void> _tombstoneAssignments({
    required OcptProjectDatabase database,
    required List<OcptTaskAssigneeRow> rows,
    required OcptRowStampService stamps,
  }) async {
    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTaskAssigneesTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }
  }

  /// Get the live milestone row [milestoneId], or null if there is none.
  Future<OcptMilestoneRow?> _liveMilestoneOrNull({
    required OcptProjectDatabase database,
    required String milestoneId,
  }) => (database.select(
    database.ocptMilestonesTable,
  )..where((table) => table.id.equals(milestoneId) & table.isDeleted.not())).getSingleOrNull();

  /// Get the live task row [taskId], or null if there is none.
  Future<OcptTaskRow?> _liveTaskOrNull({
    required OcptProjectDatabase database,
    required String taskId,
  }) => (database.select(
    database.ocptTasksTable,
  )..where((table) => table.id.equals(taskId) & table.isDeleted.not())).getSingleOrNull();

  /// Compare two milestones by date, then name, then id.
  static int _compareMilestones(OcptMilestone a, OcptMilestone b) =>
      _firstDifference([a.date.compareTo(b.date), a.name.compareTo(b.name), a.id.compareTo(b.id)]);

  /// Compare two tasks by start date, then deadline, then title, then id.
  static int _compareTasks(OcptTask a, OcptTask b) => _firstDifference([
    a.startDate.compareTo(b.startDate),
    a.deadline.compareTo(b.deadline),
    a.title.compareTo(b.title),
    a.id.compareTo(b.id),
  ]);

  /// Get the first comparison of [comparisons] that tells two values apart, or 0.
  static int _firstDifference(List<int> comparisons) =>
      comparisons.firstWhere((comparison) => comparison != 0, orElse: () => 0);
}
