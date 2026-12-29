// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_production_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

import 'ocpt_result_expectations.dart';

/// Seeds the production plan: five milestones around the shoot of September 2026 and what follows
/// it, and the tasks leading to them.
///
/// The dates are fixed, like those of the schedule, so what is late depends on the day the project
/// is opened: an unfinished task is late once its deadline is past.
Future<void> seedProduction({
  required Map<String, String> crewIds,
  required OcptProjectDatabase database,
  required OcptProductionService productionService,
}) async {
  Future<String> milestone(String name, DateTime date, [String description = ""]) =>
      productionService
          .createMilestone(database: database, name: name, date: date, description: description)
          .valueOrFail;

  Future<void> task(
    String title, {
    required DateTime start,
    required DateTime deadline,
    String? milestoneId,
    OcptTaskStatus status = OcptTaskStatus.toDo,
    List<String> positionIds = const [],
    String description = "",
  }) async {
    final taskId = await productionService
        .createTask(
          database: database,
          title: title,
          startDate: start,
          deadline: deadline,
          milestoneId: milestoneId,
        )
        .valueOrFail;
    await productionService
        .updateTask(
          database: database,
          taskId: taskId,
          status: Value(status),
          description: Value(description),
        )
        .okOrFail;
    for (final positionId in positionIds) {
      await productionService
          .assignPerson(database: database, taskId: taskId, personId: crewIds[positionId]!)
          .okOrFail;
    }
  }

  final agreements = await milestone(
    "Location agreements",
    DateTime(2026, 8, 31),
    "Every place the shoot needs, agreed in writing.",
  );
  final tests = await milestone("Camera tests", DateTime(2026, 9, 8));
  final shoot = await milestone("First day of shooting", DateTime(2026, 9, 15));
  final pictureLock = await milestone("Picture lock", DateTime(2026, 11, 16));
  final screening = await milestone(
    "Festival screening",
    DateTime(2027, 2, 2),
    "Clermont-Ferrand, short film competition.",
  );

  await task(
    "Sign the cafe filming agreement",
    start: DateTime(2026, 8, 10),
    deadline: DateTime(2026, 8, 24),
    milestoneId: agreements,
    status: OcptTaskStatus.done,
    positionIds: ["productionManager"],
  );
  await task(
    "Get the pier permit from the harbour office",
    start: DateTime(2026, 8, 10),
    deadline: DateTime(2026, 8, 31),
    milestoneId: agreements,
    status: OcptTaskStatus.done,
    positionIds: ["productionManager", "firstAssistantDirector"],
  );
  await task(
    "Book the fishing boat and its skipper",
    start: DateTime(2026, 8, 17),
    deadline: DateTime(2026, 9, 4),
    milestoneId: agreements,
    status: OcptTaskStatus.inProgress,
    positionIds: ["productionManager"],
    description: "The skipper still waits for the insurance certificate.",
  );
  await task(
    "Test the camera and lenses in the rain",
    start: DateTime(2026, 9, 2),
    deadline: DateTime(2026, 9, 7),
    milestoneId: tests,
    status: OcptTaskStatus.done,
    positionIds: ["directorOfPhotography"],
  );
  await task(
    "Weatherproof the sound kit",
    start: DateTime(2026, 9, 2),
    deadline: DateTime(2026, 9, 8),
    milestoneId: tests,
    status: OcptTaskStatus.done,
    positionIds: ["soundEngineer"],
  );
  await task(
    "Age the yellow oilskin and the satchel",
    start: DateTime(2026, 9, 2),
    deadline: DateTime(2026, 9, 8),
    milestoneId: tests,
    status: OcptTaskStatus.done,
    positionIds: ["makeupArtist"],
  );
  await task(
    "Prepare the safety briefing for the sea day",
    start: DateTime(2026, 9, 7),
    deadline: DateTime(2026, 9, 14),
    milestoneId: shoot,
    status: OcptTaskStatus.done,
    positionIds: ["director", "firstAssistantDirector", "productionManager", "gaffer"],
  );
  await task(
    "Cut the first assembly",
    start: DateTime(2026, 9, 21),
    deadline: DateTime(2026, 11, 2),
    milestoneId: pictureLock,
    status: OcptTaskStatus.inProgress,
    positionIds: ["director", "scriptSupervisor"],
  );
  await task(
    "Edit and mix the sound",
    start: DateTime(2026, 11, 17),
    deadline: DateTime(2027, 1, 15),
    milestoneId: screening,
    status: OcptTaskStatus.inProgress,
    positionIds: ["soundEngineer"],
  );
  await task(
    "Write the press kit",
    start: DateTime(2026, 12, 7),
    deadline: DateTime(2027, 1, 20),
    milestoneId: screening,
    positionIds: ["director", "productionManager"],
  );
  await task(
    "Deliver the screening copy",
    start: DateTime(2027, 1, 18),
    deadline: DateTime(2027, 1, 29),
    milestoneId: screening,
    positionIds: ["productionManager"],
  );
  await task(
    "Return the rented lamps",
    start: DateTime(2026, 9, 18),
    deadline: DateTime(2026, 9, 25),
    status: OcptTaskStatus.done,
    positionIds: ["gaffer"],
  );
  await task("Thank the town hall", start: DateTime(2026, 9, 21), deadline: DateTime(2026, 10, 2));
}
