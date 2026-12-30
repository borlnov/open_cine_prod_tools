// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_production_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

import '../../../ocpt_result_expectations.dart';

/// The rows the calls of this file work on.
typedef _Fixture = ({String milestone, String task});

/// Run the tests of what [OcptProductionService] answers when the database fails or refuses.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> testDeviceId() async => "test-device";
  final service = OcptProductionService(logger: const SilentLogger(), deviceId: testDeviceId);

  const tables = ["milestones", "tasks", "task_assignees"];

  late OcptProjectDatabase database;
  late _Fixture rows;

  /// Insert two people, one milestone and one task of it, taken on by the first of them.
  Future<_Fixture> seed() async {
    for (final id in ["person-1", "person-2"]) {
      await database.into(database.ocptPeopleTable).insert(OcptPeopleTableCompanion.insert(id: id));
    }
    final milestone = await service
        .createMilestone(database: database, date: DateTime(2026, 5))
        .valueOrFail;
    final task = await service
        .createTask(
          database: database,
          startDate: DateTime(2026, 4),
          deadline: DateTime(2026, 4, 12),
          milestoneId: milestone,
        )
        .valueOrFail;
    await service.assignPerson(database: database, taskId: task, personId: "person-1").okOrFail;

    return (milestone: milestone, task: task);
  }

  setUp(() async {
    database = OcptProjectDatabase.memory();
    rows = await seed();
  });

  tearDown(() async {
    await database.close();
  });

  /// Every write of the service, with an input that changes a row.
  final writes = <String, Future<MixinResultStatus> Function(_Fixture)>{
    "createMilestone": (r) async =>
        (await service.createMilestone(database: database, date: DateTime(2026, 6))).status,
    "createTask": (r) async => (await service.createTask(
      database: database,
      startDate: DateTime(2026, 6),
      deadline: DateTime(2026, 6, 2),
    )).status,
    "updateMilestone": (r) async => (await service.updateMilestone(
      database: database,
      milestoneId: r.milestone,
      name: const Value("Changed"),
    )).status,
    "updateTask": (r) async => (await service.updateTask(
      database: database,
      taskId: r.task,
      title: const Value("Changed"),
    )).status,
    "assignPerson": (r) async => (await service.assignPerson(
      database: database,
      taskId: r.task,
      personId: "person-2",
    )).status,
    "unassignPerson": (r) async => (await service.unassignPerson(
      database: database,
      taskId: r.task,
      personId: "person-1",
    )).status,
    "deleteMilestone": (r) async =>
        (await service.deleteMilestone(database: database, milestoneId: r.milestone)).status,
    "deleteTask": (r) async =>
        (await service.deleteTask(database: database, taskId: r.task)).status,
  };

  /// Every read of the service.
  final reads = <String, Future<MixinResultStatus> Function(_Fixture)>{
    "loadPlan": (r) async => (await service.loadPlan(database: database)).status,
  };

  /// Every row of the tables the service writes, plus the stamps, as a comparable text.
  Future<String> snapshot() async {
    final buffer = StringBuffer();
    for (final table in [...tables, "row_field_versions"]) {
      final result = await database.customSelect("SELECT * FROM $table ORDER BY 1, 2, 3").get();
      buffer.writeln("$table: ${[for (final row in result) row.data]}");
    }

    return buffer.toString();
  }

  group("every write answers a database error when the database refuses it", () {
    for (final entry in writes.entries) {
      test("${entry.key} writes nothing", () async {
        // The call must change something when nothing is wrong, or the refusal proves nothing.
        final before = await snapshot();
        expect(await entry.value(rows), OcptDatabaseStatus.ok);
        expect(await snapshot(), isNot(before), reason: "the input changes no row");
        await database.close();
        database = OcptProjectDatabase.memory();
        rows = await seed();

        final untouched = await snapshot();
        for (final table in tables) {
          for (final verb in ["INSERT", "UPDATE"]) {
            await database.customStatement(
              "CREATE TRIGGER refuse_${verb.toLowerCase()}_$table BEFORE $verb ON $table "
              "BEGIN SELECT RAISE(ABORT, 'refused'); END",
            );
          }
        }

        final status = await entry.value(rows);

        expect(status, OcptDatabaseStatus.databaseError);
        expect(await snapshot(), untouched, reason: "the failed call rolled back whole");
      });
    }
  });

  group("every method answers a database error when its tables are gone", () {
    for (final entry in {...writes, ...reads}.entries) {
      test("${entry.key} answers a database error", () async {
        for (final table in tables) {
          await database.customStatement("ALTER TABLE $table RENAME TO ${table}_gone");
        }

        expect(await entry.value(rows), OcptDatabaseStatus.databaseError);
      });
    }
  });

  group("on the database of a version being previewed", () {
    test("every write is refused as a call that went well, and writes nothing", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      addTearDown(preview.close);
      final previous = database;
      database = preview;
      final untouched = await snapshot();

      for (final entry in writes.entries) {
        expect(await entry.value(rows), OcptDatabaseStatus.ok, reason: entry.key);
      }

      expect(await snapshot(), untouched);
      database = previous;
    });

    test("a write that answers an id answers none", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      addTearDown(preview.close);

      final created = await service
          .createMilestone(database: preview, date: DateTime(2026, 6))
          .maybeValueOrFail;

      expect(created, isNull);
    });
  });
}
