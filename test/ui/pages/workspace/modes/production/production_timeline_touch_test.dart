// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_shapes.dart';

import 'production_test_doubles.dart';

/// Run the tests of the fingers on the bars of the production timeline.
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

  /// The touch target of the knob [end], `start` or `deadline`, of the bar of [taskId].
  Finder handleOf(String taskId, String end) =>
      find.descendant(of: barOf(taskId), matching: find.byKey(ValueKey("$end-handle")));

  /// The knob drawn at the end [end] of the bar of [taskId].
  Finder knobOf(String taskId, String end) =>
      find.descendant(of: handleOf(taskId, end), matching: find.byType(OcptProductionTimelineKnob));

  /// The horizontal scroll of the days.
  ScrollController daysOf(WidgetTester tester) => tester
      .widget<SingleChildScrollView>(find.byKey(const Key("production-timeline-days")))
      .controller!;

  /// The vertical scroll of the names.
  ScrollController rowsOf(WidgetTester tester) =>
      tester.widget<ListView>(find.byKey(const Key("production-timeline-labels"))).controller!;

  /// Seed a task from 13 to 17 April, and a far one so that the days scroll, and return the first's
  /// id.
  Future<String> seedScout([DateTime? start, DateTime? deadline]) async {
    final id = await harness.seedTask(
      "Scout",
      start ?? DateTime(2026, 4, 13),
      deadline ?? DateTime(2026, 4, 17),
    );
    await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
    return id;
  }

  /// The dates of the task [taskId] read back.
  Future<(DateTime, DateTime)> readDates(WidgetTester tester, String taskId) async {
    final plan = await tester.runAsync(harness.readPlan);
    final task = plan!.tasks.singleWhere((task) => task.id == taskId);
    return (task.startDate, task.deadline);
  }

  /// The opacity the bar of [rowId] is painted at.
  double opacityOf(WidgetTester tester, String rowId) => tester
      .widget<Opacity>(find.descendant(of: barOf(rowId), matching: find.byType(Opacity)).first)
      .opacity;

  /// Tap the bar of [rowId] to select it.
  Future<void> select(WidgetTester tester, String rowId) async {
    await tester.tap(zoneOf(rowId));
    await settle(tester);
  }

  /// Drag the finger from [from] by [delta] in small steps, as a finger does.
  Future<void> swipe(WidgetTester tester, Offset from, Offset delta) async {
    final gesture = await tester.startGesture(from);
    for (var step = 1; step <= 10; step++) {
      await gesture.moveTo(from + delta * (step / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settle(tester);
  }

  for (final end in ["start", "deadline"]) {
    modeTest("a finger takes the $end knob before the scrolls, at Android's slop", (tester) async {
      final taskId = await seedScout();
      await tester.runAsync(() async {
        for (var index = 0; index < 40; index++) {
          await harness.seedTask("Task $index", DateTime(2026, 4, 14), DateTime(2026, 4, 18));
        }
      });
      await harness.mount(tester, touchSlop: 8);
      await select(tester, taskId);
      final offset = daysOf(tester).offset;

      // A finger that starts by going down, then along the days.
      final from = tester.getCenter(knobOf(taskId, end));
      final gesture = await tester.startGesture(from);
      for (final delta in const [
        Offset(0, -10),
        Offset(0, -20),
        Offset(22, -20),
        Offset(44, -20),
      ]) {
        await gesture.moveTo(from + delta);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await settle(tester);

      expect(daysOf(tester).offset, offset);
      expect(rowsOf(tester).offset, 0);
      expect(
        await readDates(tester, taskId),
        end == "start"
            ? (DateTime(2026, 4, 15), DateTime(2026, 4, 17))
            : (DateTime(2026, 4, 13), DateTime(2026, 4, 19)),
      );
    });
  }

  modeTest("a second finger on a knob resizes and does not zoom", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester, touchSlop: 8);
    await select(tester, taskId);
    final width = tester.widget<OcptProductionTimelineBar>(barOf(taskId)).scale.dayWidth;
    final from = tester.getCenter(knobOf(taskId, "deadline"));

    final resting = await tester.startGesture(from + const Offset(150, 100), pointer: 11);
    await tester.pump(const Duration(milliseconds: 20));
    final knob = await tester.startGesture(from, pointer: 12);
    await tester.pump(const Duration(milliseconds: 20));
    for (final x in const [-11.0, -22.0, -44.0]) {
      await knob.moveTo(from + Offset(x, 0));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(tester.widget<OcptProductionTimelineBar>(barOf(taskId)).scale.dayWidth, width);
    await knob.up();
    await resting.up();
    await settle(tester);

    expect(tester.widget<OcptProductionTimelineBar>(barOf(taskId)).scale.dayWidth, width);
    expect(await readDates(tester, taskId), (DateTime(2026, 4, 13), DateTime(2026, 4, 15)));
  });

  modeTest("the knobs are round, at least 40 px of target mostly outside the bar", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester);
    expect(handleOf(taskId, "start"), findsNothing);
    await select(tester, taskId);

    final body = tester.getRect(bodyOf(taskId));
    for (final end in ["start", "deadline"]) {
      final target = tester.getRect(handleOf(taskId, end));
      final knob = tester.getRect(knobOf(taskId, end));
      expect(knob.size, const Size(16, 16));
      expect(knob.center.dx, closeTo(end == "start" ? body.left : body.right, 0.5));
      expect(target.width, greaterThanOrEqualTo(40));
      expect(target.height, tester.getSize(barOf(taskId)).height);
      expect(target.intersect(body).width, lessThan(target.width / 2));
    }
  });

  for (final dayCount in [1, 3]) {
    modeTest("a short bar of $dayCount days keeps its knobs outside, its middle free", (
      tester,
    ) async {
      await harness.propertiesManager.productionDayWidth.store(7);
      final taskId = await seedScout(DateTime(2026, 4, 13), DateTime(2026, 4, 12 + dayCount));
      await harness.mount(tester, touchSlop: 8);
      await select(tester, taskId);

      final body = tester.getRect(bodyOf(taskId));
      final start = tester.getRect(handleOf(taskId, "start"));
      final deadline = tester.getRect(handleOf(taskId, "deadline"));
      expect(start.right, lessThanOrEqualTo(body.left));
      expect(deadline.left, greaterThanOrEqualTo(body.right));
      expect(tester.getRect(knobOf(taskId, "start")).right, lessThanOrEqualTo(body.left));
      expect(tester.getRect(knobOf(taskId, "deadline")).left, greaterThanOrEqualTo(body.right));

      final gesture = await tester.startGesture(body.center);
      await tester.pump(const Duration(seconds: 1));
      await gesture.moveBy(const Offset(21, 0));
      await tester.pumpAndSettle();
      await gesture.up();
      await settle(tester);
      expect(await readDates(tester, taskId), (
        DateTime(2026, 4, 16),
        DateTime(2026, 4, 15 + dayCount),
      ));
    });
  }

  modeTest("a mouse drags a knob, with the resize cursor", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester);
    await select(tester, taskId);
    final from = tester.getCenter(knobOf(taskId, "deadline"));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
    await mouse.addPointer(location: from);
    addTearDown(mouse.removePointer);
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.resizeLeftRight,
    );
    await mouse.down(from);
    await mouse.moveBy(const Offset(44, 0));
    await tester.pumpAndSettle();
    await mouse.up();
    await settle(tester);

    expect(await readDates(tester, taskId), (DateTime(2026, 4, 13), DateTime(2026, 4, 19)));
  });

  modeTest("a bar is see-through and raised while held, by each of the ways", (tester) async {
    final taskId = await seedScout();
    await harness.mount(tester);
    expect(opacityOf(tester, taskId), 1);

    final press = await tester.startGesture(tester.getCenter(zoneOf(taskId)));
    await tester.pump(const Duration(seconds: 1));
    expect(opacityOf(tester, taskId), 0.6);
    await press.up();
    await settle(tester);
    expect(opacityOf(tester, taskId), 1);

    await select(tester, taskId);
    final handle = await tester.startGesture(tester.getCenter(knobOf(taskId, "deadline")));
    await tester.pumpAndSettle();
    expect(opacityOf(tester, taskId), 0.6);
    await handle.cancel();
    await settle(tester);
    expect(opacityOf(tester, taskId), 1);

    final mouse = await tester.startGesture(
      tester.getCenter(zoneOf(taskId)),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(66, 0));
    await tester.pumpAndSettle();
    expect(opacityOf(tester, taskId), 0.6);
    await mouse.up();
    await settle(tester);
    expect(opacityOf(tester, taskId), 1);
  });

  modeTest("a milestone's diamond is see-through while held", (tester) async {
    final milestoneId = await harness.seedMilestone("Shoot", DateTime(2026, 4, 20));
    await harness.mount(tester);

    final press = await tester.startGesture(tester.getCenter(zoneOf(milestoneId)));
    await tester.pump(const Duration(seconds: 1));
    expect(opacityOf(tester, milestoneId), 0.6);
    await press.up();
    await settle(tester);
    expect(opacityOf(tester, milestoneId), 1);
  });

  modeTest("the start knob of a task on the first day of the axis can be reached", (tester) async {
    final taskId = await seedScout(DateTime(2026, 4), DateTime(2026, 4, 5));
    await harness.mount(tester, touchSlop: 8);
    await select(tester, taskId);
    // March is shown before April, which leaves the knob its room: scroll the bar's start in.
    daysOf(tester).jumpTo(31 * 22 - 200);
    await tester.pumpAndSettle();

    await swipe(tester, tester.getCenter(knobOf(taskId, "start")), const Offset(44, 0));

    expect(await readDates(tester, taskId), (DateTime(2026, 4, 3), DateTime(2026, 4, 5)));
  });

  modeTest("on a phone, the row tapped stays in view above the sheet", (tester) async {
    late final List<String> ids;
    await tester.runAsync(() async {
      ids = [
        for (var index = 0; index < 20; index++)
          await harness.seedTask("Task $index", DateTime(2026, 4, 13), DateTime(2026, 4, 17)),
      ];
    });
    await harness.mount(tester, size: const Size(390, 844), touchSlop: 8);
    // The lowest of the rows on screen.
    final list = tester.getRect(find.byKey(const Key("production-timeline-labels")));
    final shown = [
      for (final id in ids)
        if (zoneOf(id).evaluate().isNotEmpty && tester.getRect(zoneOf(id)).bottom <= list.bottom)
          id,
    ]..sort((a, b) => tester.getRect(zoneOf(a)).top.compareTo(tester.getRect(zoneOf(b)).top));
    final last = shown.last;
    final at = tester.getRect(zoneOf(last));
    await tester.tapAt(Offset(at.left + 4, at.center.dy));
    await settle(tester);

    final sheet = tester.getRect(find.byKey(const Key("workspace-sheet")));
    final shrunk = tester.getRect(find.byKey(const Key("production-timeline-labels")));
    final row = tester.getRect(barOf(last));
    expect(shrunk.bottom, lessThanOrEqualTo(sheet.top));
    expect(row.top, greaterThanOrEqualTo(shrunk.top));
    expect(row.bottom, lessThanOrEqualTo(shrunk.bottom));
    expect(handleOf(last, "deadline").hitTestable(), findsOneWidget);
  });
}
