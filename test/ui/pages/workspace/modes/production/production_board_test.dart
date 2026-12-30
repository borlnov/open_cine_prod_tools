// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_column.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_pill.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_initials_avatar.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// Run the tests of the production mode's board.
void main() {
  final harness = ProductionHarness();

  setUpAll(harness.setUpAll);
  setUp(() async {
    await harness.setUp();
    await harness.propertiesManager.productionLastView.store(OcptProductionView.board);
  });
  tearDown(harness.tearDown);

  /// Run [body] as a widget test that takes the mode down once done.
  void modeTest(String description, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await harness.leave(tester);
      });

  /// Let the writes and the reads they ask for finish.
  Future<void> settle(WidgetTester tester) async {
    for (var turn = 0; turn < 10; turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pumpAndSettle();
    }
  }

  /// The column of [status].
  Finder columnOf(OcptTaskStatus status) => find.byWidgetPredicate(
    (widget) => widget is OcptProductionBoardColumn && widget.status == status,
  );

  /// The card of the task titled [title].
  Finder cardOf(String title) => find.byWidgetPredicate(
    (widget) => widget is OcptProductionBoardCard && widget.task.title == title,
  );

  /// Tell which status the column holding the card titled [title] has.
  OcptTaskStatus statusShownOf(WidgetTester tester, String title) => tester
      .widget<OcptProductionBoardColumn>(
        find.ancestor(of: cardOf(title), matching: find.byType(OcptProductionBoardColumn)),
      )
      .status;

  /// Seed a task called [title] due on `day` April.
  Future<String> seed(String title, [int day = 20]) =>
      harness.seedTask(title, DateTime(2026, 4, 10), DateTime(2026, 4, day));

  /// Put the task [taskId] at [status].
  Future<void> setStatus(WidgetTester tester, String taskId, OcptTaskStatus status) async {
    await tester.runAsync(
      () => harness.database.customStatement("UPDATE tasks SET status = ? WHERE id = ?", [
        status.name,
        taskId,
      ]),
    );
  }

  /// The status stored for the single task.
  Future<OcptTaskStatus> storedStatus(WidgetTester tester) async =>
      (await tester.runAsync(harness.readPlan))!.tasks.single.status;

  /// Count, from now on, the updates made to the tasks.
  Future<Future<int> Function()> countUpdates(WidgetTester tester) async {
    await tester.runAsync(() async {
      await harness.database.customStatement("CREATE TABLE written (id TEXT)");
      await harness.database.customStatement(
        "CREATE TRIGGER count_tasks AFTER UPDATE ON tasks "
        "BEGIN INSERT INTO written VALUES (new.id); END",
      );
    });
    return () async => (await tester.runAsync(
      () => harness.database.customSelect("SELECT id FROM written").get(),
    ))!.length;
  }

  /// Take the card titled [title] with a pointer of [kind] and move it to [to].
  Future<TestGesture> drag(
    WidgetTester tester,
    String title,
    Offset to, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
  }) async {
    final from = tester.getCenter(cardOf(title));
    final gesture = await tester.startGesture(from, kind: kind);
    if (kind != PointerDeviceKind.mouse) {
      await tester.pump(const Duration(seconds: 1));
    }
    for (var step = 1; step <= 4; step++) {
      await gesture.moveTo(from + (to - from) * (step / 4));
      await tester.pump();
    }
    return gesture;
  }

  modeTest("columns come with their counts, each in the order of its deadlines", (tester) async {
    await seed("Later", 25);
    await seed("Sooner", 14);
    final old = await seed("Finished early", 12);
    final recent = await seed("Finished late", 18);
    await setStatus(tester, old, OcptTaskStatus.done);
    await setStatus(tester, recent, OcptTaskStatus.done);
    final tr = await harness.mount(tester);

    expect(tester.getTopLeft(cardOf("Sooner")).dy, lessThan(tester.getTopLeft(cardOf("Later")).dy));
    expect(
      tester.getTopLeft(cardOf("Finished late")).dy,
      lessThan(tester.getTopLeft(cardOf("Finished early")).dy),
    );
    expect(
      find.descendant(of: columnOf(OcptTaskStatus.done), matching: find.text("2")),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: columnOf(OcptTaskStatus.inProgress),
        matching: find.text(tr.productionBoardEmptyColumn),
      ),
      findsOneWidget,
    );
  });

  modeTest("a card says its milestone, its people and what is wrong", (tester) async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 4, 2));
    await harness.seedTask("Loose", DateTime(2026, 4), DateTime(2026, 4, 30));
    final taskId = await harness.seedTask(
      "Scout",
      DateTime(2026, 4),
      DateTime(2026, 4, 9),
      milestoneId: milestoneId,
    );
    for (final name in ["Ada", "Bea", "Cleo", "Dan"]) {
      final person = await harness.seedPerson(name);
      await tester.runAsync(
        () => harness.projectsManager.productionService
            .assignPerson(database: harness.database, taskId: taskId, personId: person)
            .okOrFail,
      );
    }
    final tr = await harness.mount(tester);

    Finder onCard(Finder finder) => find.descendant(of: cardOf("Scout"), matching: finder);
    expect(onCard(find.text("Shoot")), findsOneWidget);
    expect(onCard(find.text(tr.productionBoardPeopleCount(4))), findsOneWidget);
    expect(onCard(find.byType(OcptPersonInitialsAvatar)), findsNWidgets(3));
    expect(onCard(find.text("+1")), findsOneWidget);
    expect(onCard(find.text("9 Apr")), findsOneWidget);
    expect(
      onCard(
        find.descendant(
          of: find.byType(OcptProductionPill),
          matching: find.text(tr.productionTimelineLatePill),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cardOf("Loose"), matching: find.text(tr.productionNoMilestoneGroup)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: cardOf("Loose"),
        matching: find.text(tr.productionTimelineUnassignedTooltip),
      ),
      findsOneWidget,
    );
  });

  modeTest("the filter on nobody keeps the tasks nobody takes", (tester) async {
    final taken = await seed("Taken");
    await seed("Free");
    final person = await harness.seedPerson("Ada");
    await tester.runAsync(
      () => harness.projectsManager.productionService
          .assignPerson(database: harness.database, taskId: taken, personId: person)
          .okOrFail,
    );
    final tr = await harness.mount(tester);

    await tester.tap(find.text(tr.productionFilterEveryone));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionFilterUnassigned).last);
    await tester.pumpAndSettle();

    expect(cardOf("Free"), findsOneWidget);
    expect(cardOf("Taken"), findsNothing);
  });

  modeTest("a card dragged to Done writes the status once", (tester) async {
    await seed("Scout");
    await harness.mount(tester);
    final updates = await countUpdates(tester);

    final gesture = await drag(tester, "Scout", tester.getCenter(columnOf(OcptTaskStatus.done)));
    await gesture.up();
    await tester.pump();
    await tester.pump();
    expect(statusShownOf(tester, "Scout"), OcptTaskStatus.done);
    await settle(tester);

    expect(await storedStatus(tester), OcptTaskStatus.done);
    expect(statusShownOf(tester, "Scout"), OcptTaskStatus.done);
    expect(await updates(), 1);
  });

  modeTest("a drop in its own column or outside writes nothing", (tester) async {
    await seed("Scout");
    await harness.mount(tester);
    final updates = await countUpdates(tester);

    final own = await drag(
      tester,
      "Scout",
      tester.getCenter(columnOf(OcptTaskStatus.toDo)) + const Offset(0, 200),
    );
    await own.up();
    await settle(tester);
    final outside = await drag(tester, "Scout", const Offset(700, 4));
    await outside.up();
    await settle(tester);

    expect(await updates(), 0);
    expect(find.text("Scout"), findsOneWidget);
  });

  modeTest("Escape gives a drag up", (tester) async {
    await seed("Scout");
    await harness.mount(tester);
    final updates = await countUpdates(tester);

    final gesture = await drag(tester, "Scout", tester.getCenter(columnOf(OcptTaskStatus.done)));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text("Scout"), findsOneWidget);
    await gesture.up();
    await settle(tester);

    expect(await updates(), 0);
  });

  modeTest("leaving the view during a drag writes nothing", (tester) async {
    await seed("Scout");
    final tr = await harness.mount(tester);
    final updates = await countUpdates(tester);

    final gesture = await drag(tester, "Scout", tester.getCenter(columnOf(OcptTaskStatus.done)));
    final other = await tester.startGesture(
      tester.getCenter(find.text(tr.productionViewTimeline)),
      pointer: 9,
    );
    await other.up();
    await settle(tester);
    expect(find.byType(OcptProductionBoardCard), findsNothing);
    await gesture.up();
    await settle(tester);

    expect(await updates(), 0);
    expect(tester.takeException(), isNull);
  });

  modeTest("a click opens the sheet, even with a shaky hand", (tester) async {
    await seed("Scout");
    final tr = await harness.mount(tester);
    final updates = await countUpdates(tester);

    final at = tester.getCenter(cardOf("Scout"));
    final gesture = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
    await gesture.moveBy(const Offset(3, 2));
    await tester.pump();
    await gesture.up();
    await settle(tester);

    expect(find.text(tr.productionTaskSheetLabel), findsOneWidget);
    expect(tester.widget<OcptProductionBoardCard>(cardOf("Scout")).isSelected, isTrue);
    expect(await updates(), 0);
  });

  modeTest("the menu offers the two other statuses, by keyboard too", (tester) async {
    await seed("Scout");
    final tr = await harness.mount(tester);
    final button = find.byTooltip(tr.productionBoardCardMenuTooltip("Scout"));
    Finder entry(String status) => find.text(tr.productionBoardMoveTo(status));

    Focus.of(tester.element(find.descendant(of: button, matching: find.byType(Icon))))
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(entry(tr.productionTaskStatusToDo), findsNothing);
    expect(entry(tr.productionTaskStatusInProgress), findsOneWidget);
    expect(entry(tr.productionTaskStatusDone), findsOneWidget);

    await tester.tap(entry(tr.productionTaskStatusInProgress));
    await settle(tester);

    expect(await storedStatus(tester), OcptTaskStatus.inProgress);
    expect(statusShownOf(tester, "Scout"), OcptTaskStatus.inProgress);
  });

  modeTest("a read-only preview selects, with no drag and no menu", (tester) async {
    await seed("Scout");
    await tester.runAsync(() async {
      final version = await harness.projectsManager
          .createProjectVersion(name: "First", note: "")
          .valueOrFail;
      final preview = await harness.projectsManager.previewVersion(version.id);
      expect(preview.status.isSuccess, isTrue);
    });
    final tr = await harness.mount(tester);

    expect(find.byTooltip(tr.productionBoardCardMenuTooltip("Scout")), findsNothing);
    final gesture = await drag(tester, "Scout", tester.getCenter(columnOf(OcptTaskStatus.done)));
    expect(find.text("Scout"), findsOneWidget);
    await gesture.up();
    await settle(tester);
    await tester.tap(cardOf("Scout"));
    await settle(tester);

    expect(find.text(tr.productionTaskSheetLabel), findsOneWidget);
    expect(statusShownOf(tester, "Scout"), OcptTaskStatus.toDo);
  });

  modeTest("on a phone a swipe moves on and a long press drags", (tester) async {
    await seed("Scout");
    await harness.mount(tester, size: const Size(390, 844));
    final updates = await countUpdates(tester);
    final width = tester.getSize(columnOf(OcptTaskStatus.toDo)).width;
    expect(width, closeTo(390 * 0.85, 1));

    await tester.drag(cardOf("Scout"), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(columnOf(OcptTaskStatus.inProgress)).dx, closeTo(16, 1));
    expect(await updates(), 0);

    await tester.drag(columnOf(OcptTaskStatus.inProgress), const Offset(200, 0));
    await tester.pumpAndSettle();
    final gesture = await drag(
      tester,
      "Scout",
      const Offset(380, 500),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await gesture.moveTo(const Offset(200, 500));
    await tester.pumpAndSettle();
    await gesture.up();
    await settle(tester);

    expect(await storedStatus(tester), OcptTaskStatus.done);
    expect(await updates(), 1);
  });

  modeTest("only the cards on screen are built, and one just created is shown", (tester) async {
    await tester.runAsync(() async {
      for (var index = 0; index < 300; index++) {
        await harness.seedTask("Task $index", DateTime(2026, 4), DateTime(2026, 4, 13));
      }
    });
    final tr = await harness.mount(tester);
    expect(find.byType(OcptProductionBoardCard).evaluate().length, lessThan(40));

    await tester.tap(find.text(tr.productionNewAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewTaskAction));
    await settle(tester);

    expect(cardOf(tr.productionDefaultTaskName).hitTestable(), findsOneWidget);
  });

  for (final locale in const [Locale("en", "GB"), Locale("fr")]) {
    for (final scale in const [1.0, 1.6]) {
      for (final size in const [Size(390, 844), Size(900, 700)]) {
        modeTest("nothing overflows at ${size.width}, $locale scaled $scale", (tester) async {
          final milestoneId = await harness.seedMilestone(
            "A milestone with a name far too long to hold on one line of a phone",
            DateTime(2026, 4, 2),
          );
          final taskId = await harness.seedTask(
            "A task with a title far too long to hold on one line of a phone screen",
            DateTime(2025),
            DateTime(2025, 4, 9),
            milestoneId: milestoneId,
          );
          for (final name in ["Anne-Marie-Bernadette", "Bartholomew-Maximilian", "Cleo", "Dan"]) {
            final person = await harness.seedPerson(name);
            await tester.runAsync(
              () => harness.projectsManager.productionService
                  .assignPerson(database: harness.database, taskId: taskId, personId: person)
                  .okOrFail,
            );
          }
          final single = await harness.seedTask("One", DateTime(2026, 4), DateTime(2026, 4, 30));
          await tester.runAsync(
            () => harness.projectsManager.productionService
                .assignPerson(
                  database: harness.database,
                  taskId: single,
                  personId: "person-Anne-Marie-Bernadette",
                )
                .okOrFail,
          );
          await harness.mount(tester, size: size, textScale: scale, locale: locale);
          expect(tester.takeException(), isNull);

          final tr = Tr.of(tester.element(columnOf(OcptTaskStatus.toDo)));
          await tester.tap(find.byTooltip(tr.productionBoardCardMenuTooltip("One")));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final isSecondEarly in [true, false]) {
    final when = isSecondEarly ? "before the first card is taken" : "while a card is held";
    modeTest("a second finger put down $when moves nothing", (tester) async {
      final scout = await seed("Scout");
      final far = await seed("Far", 25);
      await harness.mount(tester);
      final done = tester.getCenter(columnOf(OcptTaskStatus.done));
      final progress = tester.getCenter(columnOf(OcptTaskStatus.inProgress));

      final first = await tester.startGesture(tester.getCenter(cardOf("Scout")));
      await tester.pump(Duration(milliseconds: isSecondEarly ? 100 : 1000));
      final second = await tester.startGesture(tester.getCenter(cardOf("Far")));
      await tester.pump(const Duration(seconds: 1));
      await first.moveTo(done);
      await tester.pump();
      await second.moveTo(progress);
      await tester.pump();
      await second.up();
      await tester.pump();
      await first.up();
      await settle(tester);

      final plan = await tester.runAsync(harness.readPlan);
      final statuses = {for (final task in plan!.tasks) task.id: task.status};
      expect(statuses[scout], OcptTaskStatus.done);
      expect(statuses[far], OcptTaskStatus.toDo);
    });
  }
}
