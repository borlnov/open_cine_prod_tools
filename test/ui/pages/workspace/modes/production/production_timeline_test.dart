// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_pill.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_label.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_legend.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_shapes.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_initials_avatar.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// Run the tests of the production mode's timeline.
void main() {
  final harness = ProductionHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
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

  /// The bar of the row [rowId].
  Finder barOf(String rowId) => find.byWidgetPredicate(
    (widget) => widget is OcptProductionTimelineBar && widget.rowId == rowId,
  );

  /// The gesture zone of the bar of the row [rowId].
  Finder zoneOf(String rowId) =>
      find.descendant(of: barOf(rowId), matching: find.byKey(const ValueKey("bar")));

  /// The painted body of the bar of the task [taskId].
  Finder bodyOf(String taskId) =>
      find.descendant(of: barOf(taskId), matching: find.byType(OcptProductionTimelineBarShape));

  /// The horizontal scroll of the days.
  ScrollController daysOf(WidgetTester tester) => tester
      .widget<SingleChildScrollView>(find.byKey(const Key("production-timeline-days")))
      .controller!;

  /// The vertical scroll of the names.
  ScrollController namesOf(WidgetTester tester) =>
      tester.widget<ListView>(find.byKey(const Key("production-timeline-labels"))).controller!;

  /// Seed a task running from 13 to 17 April, and return its id.
  Future<String> seedScout([String title = "Scout"]) =>
      harness.seedTask(title, DateTime(2026, 4, 13), DateTime(2026, 4, 17));

  /// The single task read back, as its first and last days.
  Future<(DateTime, DateTime)> readDates(WidgetTester tester) async {
    final plan = await tester.runAsync(harness.readPlan);
    final task = plan!.tasks.single;
    return (task.startDate, task.deadline);
  }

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

  /// Drag [from] by [dx] pixels with a mouse.
  Future<void> mouseDrag(WidgetTester tester, Offset from, double dx) async {
    final gesture = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    for (var step = 1; step <= 4; step++) {
      await gesture.moveTo(from + Offset(dx * step / 4, 0));
      await tester.pump();
    }
    await gesture.up();
    await settle(tester);
  }

  /// Press [key], with Shift when asked.
  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, {bool isShift = false}) async {
    if (isShift) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    }
    await tester.sendKeyEvent(key);
    if (isShift) {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }
    await settle(tester);
  }

  modeTest("today opens at the first third, and Today brings it back", (tester) async {
    await harness.seedTask("Old", DateTime(2026, 1, 20), DateTime(2026, 1, 21));
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    final tr = await harness.mount(tester);
    final days = daysOf(tester);
    // The axis starts on 1 January: 12 April is 101 days later.
    final viewport = days.position.viewportDimension;
    final expected = 101 * 22 - viewport / 3;
    expect(days.offset, closeTo(expected, 1));

    days.jumpTo(0);
    await tester.tap(find.text(tr.productionTodayAction).first);
    await tester.pumpAndSettle();
    expect(days.offset, closeTo(expected, 1));
  });

  modeTest("a change of zoom keeps the day at the centre", (tester) async {
    await harness.seedTask("Old", DateTime(2026), DateTime(2026, 1, 2));
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    final tr = await harness.mount(tester);
    final days = daysOf(tester);
    final viewport = days.position.viewportDimension;
    final centre = (days.offset + viewport / 2) / 22;

    await tester.tap(find.text(tr.productionZoomMonths));
    await settle(tester);

    expect((days.offset + viewport / 2) / 7, closeTo(centre, 0.2));
  });

  modeTest("an earlier start of the axis keeps the days on screen", (tester) async {
    final scout = await seedScout();
    final far = await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    await harness.mount(tester);
    final before = tester.getTopLeft(bodyOf(far));
    final offset = daysOf(tester).offset;

    // Twenty days back, past the first day of the axis.
    await mouseDrag(tester, tester.getCenter(zoneOf(scout)), -22.0 * 20);

    final plan = await tester.runAsync(harness.readPlan);
    expect(plan!.tasks.singleWhere((task) => task.id == scout).startDate, DateTime(2026, 3, 24));
    expect(daysOf(tester).offset, closeTo(offset + 31 * 22, 1));
    expect(tester.getTopLeft(bodyOf(far)).dx, closeTo(before.dx, 0.5));
  });

  modeTest("dragging a bar by three days writes both dates once", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester);
    final updates = await countUpdates(tester);
    final before = tester.getTopLeft(bodyOf(taskId));

    await mouseDrag(tester, tester.getCenter(zoneOf(taskId)), 66);

    expect(await readDates(tester), (DateTime(2026, 4, 16), DateTime(2026, 4, 20)));
    expect(await updates(), 1);
    expect(tester.getTopLeft(bodyOf(taskId)).dx, closeTo(before.dx + 66, 0.5));
  });

  modeTest("the dates show during the gesture, and Escape writes nothing", (tester) async {
    final taskId = await seedScout();
    final tr = await harness.mount(tester);
    final updates = await countUpdates(tester);
    final before = tester.getTopLeft(bodyOf(taskId));

    final gesture = await tester.startGesture(
      tester.getCenter(zoneOf(taskId)),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(66, 0));
    await tester.pumpAndSettle();
    expect(find.text(tr.productionTimelineDateRange("16 Apr", "20 Apr")), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(bodyOf(taskId)), before);
    await gesture.moveBy(const Offset(66, 0));
    await gesture.up();
    await settle(tester);

    expect(await updates(), 0);
  });

  modeTest("a cancelled pointer and a change of view write nothing", (tester) async {
    final taskId = await seedScout();
    final tr = await harness.mount(tester);
    final updates = await countUpdates(tester);

    final first = await tester.startGesture(
      tester.getCenter(zoneOf(taskId)),
      kind: PointerDeviceKind.mouse,
    );
    await first.moveBy(const Offset(66, 0));
    await tester.pump();
    await first.cancel();
    await settle(tester);

    final second = await tester.startGesture(
      tester.getCenter(zoneOf(taskId)),
      kind: PointerDeviceKind.mouse,
    );
    await second.moveBy(const Offset(66, 0));
    await tester.pump();
    await tester.tap(find.text(tr.productionViewBoard));
    await tester.pumpAndSettle();
    await second.up();
    await settle(tester);

    expect(await updates(), 0);
    await tester.tap(find.text(tr.productionViewTimeline));
    await settle(tester);
    expect(find.textContaining("→"), findsNothing);
  });

  modeTest("the left edge stops at one day", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester);
    final left = tester.getRect(bodyOf(taskId)).left;
    final y = tester.getCenter(zoneOf(taskId)).dy;

    await mouseDrag(tester, Offset(left + 1, y), 300);

    expect(await readDates(tester), (DateTime(2026, 4, 17), DateTime(2026, 4, 17)));
  });

  modeTest("the right edge moves the deadline alone", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester);
    final rect = tester.getRect(bodyOf(taskId));

    await mouseDrag(tester, Offset(rect.right - 1, rect.center.dy), 44);

    expect(await readDates(tester), (DateTime(2026, 4, 13), DateTime(2026, 4, 19)));
  });

  modeTest("a click opens the sheet and writes nothing, even with a shaky hand", (tester) async {
    final taskId = await seedScout();
    final tr = await harness.mount(tester);
    final updates = await countUpdates(tester);

    await mouseDrag(tester, tester.getCenter(zoneOf(taskId)), 2);

    expect(find.text(tr.productionTaskSheetLabel), findsOneWidget);
    expect(await updates(), 0);
  });

  modeTest("opening the sheet keeps the days where they are", (tester) async {
    final taskId = await seedScout();
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    await harness.mount(tester);
    daysOf(tester).jumpTo(100);
    await tester.pumpAndSettle();

    await tester.tap(zoneOf(taskId));
    await settle(tester);

    expect(daysOf(tester).offset, 100);
  });

  modeTest("the arrows move the selected bar, again after its row changed place", (tester) async {
    final first = await seedScout();
    await harness.seedTask("Cast", DateTime(2026, 4, 14), DateTime(2026, 4, 18));
    await harness.mount(tester);

    Future<OcptTask> read() async =>
        (await tester.runAsync(harness.readPlan))!.tasks.singleWhere((task) => task.id == first);

    await tester.tap(zoneOf(first));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowRight);
    // Now after the other task by its start.
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowRight, isShift: true);
    await press(tester, LogicalKeyboardKey.arrowLeft, isShift: true);
    await press(tester, LogicalKeyboardKey.arrowRight, isShift: true);

    final task = await read();
    expect((task.startDate, task.deadline), (DateTime(2026, 4, 16), DateTime(2026, 4, 21)));
  });

  modeTest("the arrows leave the plan alone while a field has the focus", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester);
    await tester.tap(zoneOf(taskId));
    await settle(tester);
    final updates = await countUpdates(tester);

    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowLeft, isShift: true);

    expect(await updates(), 0);
  });

  modeTest("a swipe on a bar scrolls, and a long press then a drag moves it", (tester) async {
    final taskId = await seedScout();
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    await harness.mount(tester, size: const Size(900, 700));
    final updates = await countUpdates(tester);
    final before = daysOf(tester).offset;

    await tester.drag(zoneOf(taskId), const Offset(-100, 0));
    await settle(tester);
    expect(daysOf(tester).offset, greaterThan(before + 50));
    expect(await updates(), 0);

    final gesture = await tester.startGesture(tester.getCenter(zoneOf(taskId)));
    await tester.pump(const Duration(seconds: 1));
    await gesture.moveBy(const Offset(66, 0));
    await tester.pumpAndSettle();
    await gesture.up();
    await settle(tester);

    final plan = await tester.runAsync(harness.readPlan);
    expect(plan!.tasks.singleWhere((task) => task.id == taskId).startDate, DateTime(2026, 4, 16));
    expect(await updates(), 1);
  });

  modeTest("a finger drags the edges of the selected bar only", (tester) async {
    final taskId = await seedScout();
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    await harness.mount(tester);
    Finder handle(String name) =>
        find.descendant(of: barOf(taskId), matching: find.byKey(ValueKey("$name-handle")));

    expect(handle("deadline"), findsNothing);
    await tester.tap(zoneOf(taskId));
    await settle(tester);
    expect(tester.getSize(handle("deadline")).width, greaterThanOrEqualTo(32));

    final from = tester.getRect(handle("deadline")).centerRight - const Offset(6, 0);
    await tester.dragFrom(from, const Offset(44, 0));
    await settle(tester);

    final plan = await tester.runAsync(harness.readPlan);
    final task = plan!.tasks.singleWhere((task) => task.id == taskId);
    expect((task.startDate, task.deadline), (DateTime(2026, 4, 13), DateTime(2026, 4, 19)));
  });

  modeTest("a milestone's diamond moves without its tasks", (tester) async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 4, 20));
    await harness.seedTask(
      "Scout",
      DateTime(2026, 4, 13),
      DateTime(2026, 4, 17),
      milestoneId: milestoneId,
    );
    await harness.mount(tester);

    await mouseDrag(tester, tester.getCenter(zoneOf(milestoneId)), 44);

    final plan = await tester.runAsync(harness.readPlan);
    expect(plan!.milestones.single.date, DateTime(2026, 4, 22));
    expect(plan.tasks.single.deadline, DateTime(2026, 4, 17));
  });

  modeTest("folding a milestone leaves a span, and a new task unfolds it", (tester) async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 4, 20));
    final taskId = await harness.seedTask(
      "Scout",
      DateTime(2026, 4, 13),
      DateTime(2026, 4, 17),
      milestoneId: milestoneId,
    );
    final tr = await harness.mount(tester);

    await tester.tap(find.byTooltip(tr.productionTimelineFoldTooltip("Shoot")));
    await tester.pumpAndSettle();
    expect(barOf(taskId), findsNothing);
    expect(find.text("Scout"), findsNothing);
    expect(find.byKey(const ValueKey("summary")), findsOneWidget);

    await tester.tap(zoneOf(milestoneId));
    await settle(tester);
    await tester.tap(find.text(tr.productionTaskForMilestoneAction));
    await settle(tester);

    expect(barOf(taskId), findsOneWidget);
    expect(find.byKey(const ValueKey("summary")), findsNothing);
  });

  modeTest("a read-only preview selects but takes no gesture and no key", (tester) async {
    final taskId = await seedScout();
    await tester.runAsync(() async {
      final version = await harness.projectsManager
          .createProjectVersion(name: "First", note: "")
          .valueOrFail;
      final preview = await harness.projectsManager.previewVersion(version.id);
      expect(preview.status.isSuccess, isTrue);
    });
    final tr = await harness.mount(tester);
    final before = tester.getTopLeft(bodyOf(taskId));

    final gesture = await tester.startGesture(
      tester.getCenter(zoneOf(taskId)),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(66, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(bodyOf(taskId)), before);
    await gesture.up();
    await settle(tester);

    await tester.tap(zoneOf(taskId));
    await settle(tester);
    expect(find.text(tr.productionTaskSheetLabel), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowRight);

    expect(find.byKey(const ValueKey("deadline-handle")), findsNothing);
    final cursors = tester
        .widgetList<MouseRegion>(
          find.descendant(of: barOf(taskId), matching: find.byType(MouseRegion)),
        )
        .map((region) => region.cursor);
    expect(cursors, isNot(contains(SystemMouseCursors.resizeLeftRight)));
    expect(cursors, isNot(contains(SystemMouseCursors.grab)));
  });

  modeTest("only the rows on screen are built, ten years away included", (tester) async {
    await tester.runAsync(() async {
      for (var index = 0; index < 300; index++) {
        await harness.seedTask("Task $index", DateTime(2026, 4, 12), DateTime(2026, 4, 20));
      }
      await harness.seedTask("Far", DateTime(2036, 4), DateTime(2036, 4, 2));
    });
    final tr = await harness.mount(tester);

    expect(find.byType(OcptProductionTimelineBar).evaluate().length, lessThan(60));
    expect(find.byType(OcptProductionTimelineLabel).evaluate().length, lessThan(60));
    expect(find.byType(Text).evaluate().length, lessThan(300));

    final days = daysOf(tester);
    final opened = days.offset;
    days.jumpTo(days.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionTodayAction).first);
    await tester.pumpAndSettle();
    expect(days.offset, closeTo(opened, 1));

    await tester.drag(find.byKey(const Key("production-timeline-labels")), const Offset(0, -400));
    await tester.pumpAndSettle();
    final bars = tester.widgetList<ListView>(find.byType(ListView)).last.controller!;
    expect(namesOf(tester).offset, greaterThan(0));
    expect(bars.offset, namesOf(tester).offset);

    bars.jumpTo(900);
    await tester.pumpAndSettle();
    expect(namesOf(tester).offset, 900);
  });

  modeTest("Shift and the wheel scroll the days", (tester) async {
    final taskId = await seedScout();
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    await harness.mount(tester);
    final before = daysOf(tester).offset;

    final pointer = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(zoneOf(taskId)));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

    expect(daysOf(tester).offset, before + 120);
  });

  modeTest("a row just created is brought into view", (tester) async {
    await tester.runAsync(() async {
      for (var index = 0; index < 60; index++) {
        await harness.seedTask("Task $index", DateTime(2026, 4), DateTime(2026, 4, 2));
      }
    });
    final tr = await harness.mount(tester);
    daysOf(tester).jumpTo(0);
    await tester.pumpAndSettle();

    await tester.tap(find.text(tr.productionNewAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewTaskAction));
    await settle(tester);

    final plan = await tester.runAsync(harness.readPlan);
    final created = plan!.tasks.singleWhere((task) => task.title == tr.productionDefaultTaskName);
    expect(namesOf(tester).offset, greaterThan(0));
    expect(bodyOf(created.id).hitTestable(), findsOneWidget);
  });

  modeTest("the months are written in the language of the app", (tester) async {
    await seedScout();
    await harness.mount(tester, locale: const Locale("fr"));

    expect(find.text("avr. 2026"), findsOneWidget);
  });

  modeTest("a bar says its title, its dates, its status and what is wrong", (tester) async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 4, 2));
    final late = await harness.seedTask(
      "Scout",
      DateTime(2026, 4),
      DateTime(2026, 4, 9),
      milestoneId: milestoneId,
    );
    final tr = await harness.mount(tester);

    final semantics = tester.widget<Semantics>(
      find.descendant(
        of: zoneOf(late),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label != null,
        ),
      ),
    );
    expect(
      semantics.properties.label,
      [
        tr.productionTimelineBarSemantics(
          "Scout",
          "1 Apr 2026",
          "9 Apr 2026",
          tr.productionTaskStatusToDo,
        ),
        tr.productionTaskLateNote(3),
        tr.productionTimelineAfterMilestonePill,
      ].join(", "),
    );
    expect(
      find.descendant(
        of: find.byType(OcptProductionPill),
        matching: find.text(tr.productionTimelineLatePill),
      ),
      findsOneWidget,
    );
  });

  modeTest("a fourth round counts the people beyond three", (tester) async {
    final taskId = await seedScout();
    for (final name in ["Ada", "Bea", "Cleo", "Dan"]) {
      final person = await harness.seedPerson(name);
      await tester.runAsync(
        () => harness.projectsManager.productionService
            .assignPerson(database: harness.database, taskId: taskId, personId: person)
            .okOrFail,
      );
    }
    await harness.mount(tester);

    expect(find.byType(OcptPersonInitialsAvatar), findsNWidgets(3));
    expect(find.text("+1"), findsOneWidget);
  });

  for (final locale in const [Locale("en", "GB"), Locale("fr")]) {
    for (final scale in const [1.0, 1.6]) {
      for (final size in const [Size(390, 844), Size(1400, 900)]) {
        modeTest("nothing overflows at ${size.width}, $locale scaled $scale", (tester) async {
          final milestoneId = await harness.seedMilestone(
            "A milestone with a name far too long to hold on one line of a phone",
            DateTime(2026, 4, 2),
          );
          final person = await harness.seedPerson("Anne-Marie-Bernadette");
          final taskId = await harness.seedTask(
            "A task with a title far too long to hold on one line of a phone screen",
            DateTime(2026, 4),
            DateTime(2026, 4, 9),
            milestoneId: milestoneId,
          );
          await tester.runAsync(
            () => harness.projectsManager.productionService
                .assignPerson(database: harness.database, taskId: taskId, personId: person)
                .okOrFail,
          );
          await harness.seedTask("Late one", DateTime(2026, 4, 13), DateTime(2026, 4, 30));
          await harness.mount(tester, size: size, textScale: scale, locale: locale);
          expect(tester.takeException(), isNull);
          final tr = Tr.of(tester.element(zoneOf(taskId)));
          final isPhone = size.width < 600;
          expect(
            find.text(tr.productionTimelineLegendShooting),
            isPhone ? findsNothing : findsOneWidget,
          );
          if (isPhone) {
            expect(
              find.byWidgetPredicate(
                (widget) => widget is Icon && widget.semanticLabel == tr.productionTimelineLatePill,
              ),
              findsOneWidget,
            );
          }

          final gesture = await tester.startGesture(tester.getCenter(zoneOf(milestoneId)));
          await tester.pump(const Duration(seconds: 1));
          await gesture.moveBy(const Offset(22, 0));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await gesture.cancel();
          await settle(tester);
        });
      }
    }
  }

  modeTest("a second finger on another bar writes nothing on it", (tester) async {
    final scout = await seedScout();
    final far = await harness.seedTask("Far", DateTime(2026, 4, 13), DateTime(2026, 4, 17));
    await harness.mount(tester);

    final from = tester.getCenter(zoneOf(scout));
    final first = await tester.startGesture(from);
    await tester.pump(const Duration(seconds: 1));
    await first.moveTo(from + const Offset(66, 0));
    await tester.pump();
    final second = await tester.startGesture(tester.getCenter(zoneOf(far)));
    await tester.pump(const Duration(seconds: 1));
    await second.moveBy(const Offset(-44, 0));
    await tester.pump();
    await second.up();
    await tester.pump();
    await first.moveTo(from + const Offset(88, 0));
    await tester.pump();
    await first.up();
    await settle(tester);

    final plan = await tester.runAsync(harness.readPlan);
    final dates = {for (final task in plan!.tasks) task.id: (task.startDate, task.deadline)};
    expect(dates[scout], (DateTime(2026, 4, 17), DateTime(2026, 4, 21)));
    expect(dates[far], (DateTime(2026, 4, 13), DateTime(2026, 4, 17)));
  });

  for (final dayCount in [1, 2]) {
    modeTest("in Months a bar of $dayCount days is moved by its middle", (tester) async {
      await harness.propertiesManager.productionDayWidth.store(OcptProductionZoom.months.dayWidth);
      final taskId = await harness.seedTask(
        "Short",
        DateTime(2026, 4, 13),
        DateTime(2026, 4, 12 + dayCount),
      );
      await harness.mount(tester);
      final body = tester.getRect(bodyOf(taskId));
      expect(body.width, closeTo(7.0 * dayCount, 0.01));

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
      await mouse.addPointer(location: body.center);
      addTearDown(mouse.removePointer);
      MouseCursor? cursor() => RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
      for (final x in [body.left + 0.5, body.center.dx, body.right - 0.5]) {
        await mouse.moveTo(Offset(x, body.center.dy));
        await tester.pump();
        expect(cursor(), SystemMouseCursors.grab, reason: "at ${x - body.left}");
      }
      for (final x in [body.left - 3, body.right + 3]) {
        await mouse.moveTo(Offset(x, body.center.dy));
        await tester.pump();
        expect(cursor(), SystemMouseCursors.resizeLeftRight, reason: "at ${x - body.left}");
      }
      await mouse.removePointer();

      await mouseDrag(tester, body.center, 21);
      expect(await readDates(tester), (DateTime(2026, 4, 16), DateTime(2026, 4, 15 + dayCount)));

      final moved = tester.getRect(bodyOf(taskId));
      await mouseDrag(tester, Offset(moved.right + 3, moved.center.dy), 14);
      expect(await readDates(tester), (DateTime(2026, 4, 16), DateTime(2026, 4, 17 + dayCount)));
    });
  }

  modeTest("Today stops a running scroll and tells the scrollbar", (tester) async {
    await harness.seedTask("Old", DateTime(2026), DateTime(2026, 1, 2));
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    final tr = await harness.mount(tester);
    final days = daysOf(tester);
    final expected = days.offset;
    final told = <double>[];
    days.addListener(() => told.add(days.offset));

    await tester.fling(
      find.byKey(const Key("production-timeline-days")),
      const Offset(-300, 0),
      2000,
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(days.position.isScrollingNotifier.value, isTrue);
    await tester.tap(find.text(tr.productionTodayAction).first);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(days.offset, closeTo(expected, 1));
    expect(told.last, closeTo(expected, 1));
  });

  modeTest("Today tells the scrollbar of a scroll that stands still", (tester) async {
    await harness.seedTask("Old", DateTime(2026), DateTime(2026, 1, 2));
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    final tr = await harness.mount(tester);
    final days = daysOf(tester);
    final expected = days.offset;
    days.jumpTo(0);
    await tester.pumpAndSettle();
    final told = <double>[];
    days.addListener(() => told.add(days.offset));

    await tester.tap(find.text(tr.productionTodayAction).first);
    await tester.pumpAndSettle();

    expect(told, isNotEmpty);
    expect(told.last, closeTo(expected, 1));
  });

  modeTest("a change of zoom is not undone by a running scroll", (tester) async {
    await harness.seedTask("Old", DateTime(2026), DateTime(2026, 1, 2));
    await harness.seedTask("Far", DateTime(2027, 8), DateTime(2027, 8, 2));
    final tr = await harness.mount(tester);
    final days = daysOf(tester);
    final viewport = days.position.viewportDimension;

    await tester.fling(
      find.byKey(const Key("production-timeline-days")),
      const Offset(-300, 0),
      2000,
    );
    await tester.pump(const Duration(milliseconds: 50));
    final centre = (days.offset + viewport / 2) / 22;
    await tester.tap(find.text(tr.productionZoomMonths));
    for (var frame = 0; frame < 10; frame++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 1));
    }

    // The scroll may go on from the day at the centre, never from its old place in pixels.
    expect((days.offset + viewport / 2) / 7, closeTo(centre, 40));
    await tester.pumpAndSettle();
    expect((days.offset + viewport / 2) / 7, greaterThan(centre - 2));
    expect((days.offset + viewport / 2) / 7, lessThan(centre + 150));
  });

  modeTest("the drag label carries the year of a day of another year", (tester) async {
    final taskId = await harness.seedTask("Scout", DateTime(2025, 12, 29), DateTime(2025, 12, 30));
    final tr = await harness.mount(tester);
    daysOf(tester).jumpTo(0);
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(zoneOf(taskId)),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(22, 0));
    await tester.pumpAndSettle();

    expect(find.text(tr.productionTimelineDateRange("30 Dec 2025", "31 Dec 2025")), findsOneWidget);
    await gesture.cancel();
    await settle(tester);
  });

  modeTest("the legend says what the orange end of a bar means", (tester) async {
    await seedScout();
    final tr = await harness.mount(tester);

    expect(
      find.descendant(
        of: find.byType(OcptProductionTimelineLegend),
        matching: find.text(tr.productionTimelineAfterMilestonePill),
      ),
      findsOneWidget,
    );
  });

  for (final locale in const [Locale("en", "GB"), Locale("fr")]) {
    for (final size in const [Size(390, 844), Size(700, 900), Size(1400, 900)]) {
      modeTest("dates with a year fit at ${size.width} in $locale", (tester) async {
        final milestoneId = await harness.seedMilestone("Shoot", DateTime(2025, 9, 28));
        final taskId = await harness.seedTask(
          "Scout",
          DateTime(2025, 9, 20),
          DateTime(2025, 12, 28),
          milestoneId: milestoneId,
        );
        await harness.mount(tester, size: size, textScale: 1.6, locale: locale);
        daysOf(tester).jumpTo(0);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final at = tester.getRect(zoneOf(taskId));
        final gesture = await tester.startGesture(Offset(size.width - 40, at.center.dy));
        await tester.pump(const Duration(seconds: 1));
        await gesture.moveBy(const Offset(-22, 0));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await gesture.cancel();
        await settle(tester);
      });
    }
  }
}
