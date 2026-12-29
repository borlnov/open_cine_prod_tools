// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_task_sheet.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// A name far too long for a phone.
const String _longName =
    "Bartholomew-Maximilian Featherstonehaugh-Cholmondeley of the unit production office";

/// Run the tests of the sheets of the production mode.
void main() {
  final harness = ProductionHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Run [body] as a widget test that takes the mode down once done.
  void sheetTest(String description, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await harness.leave(tester);
      });

  /// Seed a milestone and, under it, a task titled "Scout" that is late and after it.
  Future<({String milestoneId, String taskId, String personId})> seed() async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 4, 8));
    final taskId = await harness.seedTask(
      "Scout",
      DateTime(2026, 4),
      DateTime(2026, 4, 11),
      milestoneId: milestoneId,
    );
    final personId = await harness.seedPerson("Ada");
    await harness.projectsManager.productionService
        .assignPerson(database: harness.database, taskId: taskId, personId: personId)
        .okOrFail;
    return (milestoneId: milestoneId, taskId: taskId, personId: personId);
  }

  /// Tap [target], scrolled into view first, and settle.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Find [text] in the sheet of a task, the legend of the timeline writing the statuses too.
  Finder inSheet(String text) =>
      find.descendant(of: find.byType(OcptProductionTaskSheet), matching: find.text(text));

  /// Get the text field of the sheet showing [text].
  TextField fieldShowing(WidgetTester tester, String text) => tester
      .widgetList<TextField>(find.byType(TextField))
      .firstWhere((field) => field.controller?.text == text);

  for (final size in const [Size(1400, 900), Size(390, 844)]) {
    sheetTest("a creation focuses the name with its text selected, at $size", (tester) async {
      final tr = await harness.mount(tester, size: size);

      await tap(tester, find.text(tr.productionEmptyTaskAction));

      final field = fieldShowing(tester, tr.productionDefaultTaskName);
      expect(field.focusNode!.hasFocus, isTrue);
      expect(
        field.controller!.selection,
        TextSelection(baseOffset: 0, extentOffset: tr.productionDefaultTaskName.length),
      );
      if (size.width < 600) {
        // The sheet is raised whole, over all but the header of the workspace.
        final sheet = tester.getSize(find.byKey(const Key("workspace-sheet")));
        expect(sheet.height, greaterThan(size.height * 0.7));
      }
    });
  }

  sheetTest("the sheet of a task says it is late and after its milestone", (tester) async {
    await seed();
    final tr = await harness.mount(tester);

    await tap(tester, find.text("Scout"));

    expect(find.text(tr.productionTaskLateNote(1)), findsOneWidget);
    expect(find.text(tr.productionTaskAfterMilestoneNote(3, "8 Apr")), findsOneWidget);
    expect(find.text("Ada"), findsOneWidget);
    expect(fieldShowing(tester, "Scout").focusNode!.hasFocus, isFalse);
  });

  sheetTest("a title typed then left for another row is kept", (tester) async {
    await seed();
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Scout"));

    await tester.enterText(find.byWidget(fieldShowing(tester, "Scout")), "Scouting");
    await tester.pump();
    await tap(tester, find.text("Shoot").first);

    expect((await harness.readPlan()).tasks.single.title, "Scouting");
    expect(find.text(tr.productionMilestoneProgress(0, 1), findRichText: true), findsNothing);
    expect(find.textContaining(tr.productionMilestoneProgress(0, 1)), findsOneWidget);
    expect(find.textContaining(tr.productionMilestoneElapsed(4)), findsOneWidget);
  });

  sheetTest("a title typed then leaving the mode is kept", (tester) async {
    await seed();
    await harness.mount(tester);
    await tap(tester, find.text("Scout"));
    await tester.enterText(find.byWidget(fieldShowing(tester, "Scout")), "Scouting");
    await tester.pump();

    await harness.leave(tester);

    expect((await harness.readPlan()).tasks.single.title, "Scouting");
  });

  sheetTest("the status, a removal and a person picked by position are written", (tester) async {
    final ids = await seed();
    final otherId = await harness.seedPerson("Grace");
    await harness.projectsManager.peopleService
        .addPosition(
          database: harness.database,
          personId: otherId,
          positionId: "",
          customLabel: "Location scout",
        )
        .then((result) => expect(result.isError, isFalse));
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Scout"));

    await tap(tester, inSheet(tr.productionTaskStatusDone));
    await tap(tester, find.byTooltip(tr.productionRemoveAssigneeTooltip("Ada")));
    await tap(tester, find.text(tr.productionAddPersonAction));
    await tester.enterText(
      find.widgetWithText(TextField, tr.productionPersonPickerSearchHint),
      "location",
    );
    await tester.pumpAndSettle();
    expect(find.text("Ada"), findsNothing);
    await tap(tester, find.text("Grace"));

    final task = (await harness.readPlan()).tasks.single;
    expect(task.status, OcptTaskStatus.done);
    expect(task.assigneeIds, [otherId]);
    expect(task.assigneeIds, isNot(contains(ids.personId)));
  });

  sheetTest("a date picked and a milestone picked are written", (tester) async {
    await seed();
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Scout"));

    await tap(tester, find.text("11 Apr 2026"));
    // The timeline behind the picker writes days of the month too.
    await tap(
      tester,
      find.descendant(of: find.byType(DatePickerDialog), matching: find.text("20")),
    );
    await tap(tester, find.text("OK"));
    await tap(tester, find.byType(DropdownButton<String>));
    await tap(tester, find.text(tr.productionNoMilestoneGroup).last);

    final task = (await harness.readPlan()).tasks.single;
    expect(task.deadline, DateTime(2026, 4, 20));
    expect(task.milestoneId, isNull);
  });

  sheetTest("a deletion given up writes nothing, and one confirmed deletes", (tester) async {
    await seed();
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Shoot").first);

    await tap(tester, find.text(tr.productionDeleteMilestoneAction));
    expect(
      find.text(
        "${tr.productionDeleteMilestoneConfirmMessage("Shoot")} "
        "${tr.productionDeleteMilestoneKeptTasksMessage(1)}",
      ),
      findsOneWidget,
    );
    await tap(tester, find.text(tr.productionDeleteCancelAction));
    expect((await harness.readPlan()).milestones, hasLength(1));

    await tap(tester, find.text(tr.productionDeleteMilestoneAction));
    await tap(tester, find.text(tr.productionDeleteConfirmAction));
    final plan = await harness.readPlan();
    expect(plan.milestones, isEmpty);
    expect(plan.tasks, hasLength(1));
    expect(find.text(tr.productionDeleteMilestoneAction), findsNothing);
  });

  sheetTest("a milestone with no task says nothing of tasks when deleted", (tester) async {
    await harness.seedMilestone("Shoot", DateTime(2026, 5));
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Shoot"));

    await tap(tester, find.text(tr.productionDeleteMilestoneAction));

    expect(find.text(tr.productionDeleteMilestoneConfirmMessage("Shoot")), findsOneWidget);
  });

  sheetTest("a failed write is told and the typed text stays", (tester) async {
    await seed();
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Scout"));
    await harness.database.customStatement(
      "CREATE TRIGGER refuse BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT, 'no'); END",
    );

    await tester.enterText(find.byWidget(fieldShowing(tester, "Scout")), "Scouting");
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text(tr.productionWriteError), findsOneWidget);
    expect(fieldShowing(tester, "Scouting").controller!.text, "Scouting");
  });

  sheetTest("a read-only preview offers nothing that writes", (tester) async {
    await seed();
    await tester.runAsync(() async {
      final version = await harness.projectsManager
          .createProjectVersion(name: "First", note: "")
          .valueOrFail;
      final preview = await harness.projectsManager.previewVersion(version.id);
      expect(preview.status.isSuccess, isTrue);
    });
    final tr = await harness.mount(tester);

    await tap(tester, find.text("Scout"));
    expect(fieldShowing(tester, "Scout").readOnly, isTrue);
    expect(find.text(tr.productionAddPersonAction), findsNothing);
    expect(find.text(tr.productionDeleteTaskAction), findsNothing);
    expect(find.byTooltip(tr.productionRemoveAssigneeTooltip("Ada")), findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(inSheet(tr.productionTaskStatusDone), findsNothing);

    await tap(tester, find.text("Shoot").first);
    expect(find.text(tr.productionTaskForMilestoneAction), findsNothing);
    expect(find.text(tr.productionDeleteMilestoneAction), findsNothing);
  });

  for (final locale in Tr.delegate.supportedLocales) {
    for (final scale in const [1.0, 1.6]) {
      sheetTest("no sheet overflows on a phone, $locale scaled $scale", (tester) async {
        final milestoneId = await harness.seedMilestone(_longName, DateTime(2026, 4, 8));
        final taskId = await harness.seedTask(
          "Scout $_longName",
          DateTime(2026, 4),
          DateTime(2026, 4, 11),
          milestoneId: milestoneId,
        );
        final personId = await harness.seedPerson(_longName);
        await harness.seedPerson("Second $_longName");
        await harness.projectsManager.productionService
            .assignPerson(database: harness.database, taskId: taskId, personId: personId)
            .okOrFail;
        final tr = await harness.mount(
          tester,
          size: const Size(390, 844),
          textScale: scale,
          locale: locale,
        );

        await tap(tester, find.textContaining("Scout ").first);
        await tap(tester, find.text(tr.productionAddPersonAction));
        expect(tester.takeException(), isNull);
        await tap(tester, find.text(tr.productionPersonPickerCloseAction));
        await tap(tester, find.text(tr.productionDeleteTaskAction));
        expect(tester.takeException(), isNull);
        await tap(tester, find.text(tr.productionDeleteCancelAction));
        await tap(tester, find.text(_longName).first);
        await tester.ensureVisible(find.text(tr.productionDeleteMilestoneAction));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  sheetTest("the person picker says when the Resources hold nobody", (tester) async {
    await harness.seedTask("Scout", DateTime(2026, 4, 13), DateTime(2026, 4, 17));
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Scout"));

    await tap(tester, find.text(tr.productionAddPersonAction));

    expect(find.text(tr.productionPersonPickerNobody), findsOneWidget);
    expect(find.text(tr.productionPersonPickerNoResult), findsNothing);
    await tap(tester, find.text(tr.productionPersonPickerCloseAction));
  });

  sheetTest("the person picker says when everyone is on the task already", (tester) async {
    await seed();
    final tr = await harness.mount(tester);
    await tap(tester, find.text("Scout"));

    await tap(tester, find.text(tr.productionAddPersonAction));

    expect(find.text(tr.productionPersonPickerEveryoneAssigned), findsOneWidget);
    expect(find.text(tr.productionPersonPickerNoResult), findsNothing);
    await tap(tester, find.text(tr.productionPersonPickerCloseAction));
  });

  sheetTest("the dates of another year carry it", (tester) async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2025, 12, 8));
    await harness.seedTask(
      "Scout",
      DateTime(2025, 12),
      DateTime(2025, 12, 11),
      milestoneId: milestoneId,
    );
    final tr = await harness.mount(tester);
    expect(find.text("8 Dec 2025 · 0/1"), findsOneWidget);

    await tap(tester, find.text("Scout"));

    expect(find.text(tr.productionTaskAfterMilestoneNote(3, "8 Dec 2025")), findsOneWidget);
    expect(find.text(tr.productionMilestoneChoice("Shoot", "8 Dec 2025")), findsOneWidget);
  });
}
