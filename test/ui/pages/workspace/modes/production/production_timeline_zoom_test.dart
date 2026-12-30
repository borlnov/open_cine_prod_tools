// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'production_test_doubles.dart';

/// Run the tests of the zoom of the production timeline.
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

  /// The area of the days.
  final daysFinder = find.byKey(const Key("production-timeline-days"));

  /// The horizontal scroll of the days.
  ScrollController daysOf(WidgetTester tester) =>
      tester.widget<SingleChildScrollView>(daysFinder).controller!;

  /// The vertical scroll of the names.
  ScrollController rowsOf(WidgetTester tester) =>
      tester.widget<ListView>(find.byKey(const Key("production-timeline-labels"))).controller!;

  /// The bar of the row [rowId].
  Finder barOf(String rowId) => find.byWidgetPredicate(
    (widget) => widget is OcptProductionTimelineBar && widget.rowId == rowId,
  );

  /// The gesture zone of the bar of the row [rowId].
  Finder zoneOf(String rowId) =>
      find.descendant(of: barOf(rowId), matching: find.byKey(const ValueKey("bar")));

  /// The width of a day on screen.
  double dayWidthOf(WidgetTester tester) => tester
      .widgetList<OcptProductionTimelineBar>(find.byType(OcptProductionTimelineBar))
      .first
      .scale
      .dayWidth;

  /// The width stored on the device, or null.
  Future<double?> storedOf(WidgetTester tester) async =>
      tester.runAsync(() => harness.propertiesManager.productionDayWidth.loadOr(-1));

  /// The days from the start of the axis to the point [x] of the screen.
  double dayAt(WidgetTester tester, double x) =>
      (daysOf(tester).offset + x - tester.getTopLeft(daysFinder).dx) / dayWidthOf(tester);

  /// Seed sixty tasks, a long way from each end of the axis, and return the first one's id.
  Future<String> seedPlan(WidgetTester tester) async {
    late final String first;
    await tester.runAsync(() async {
      first = await harness.seedTask("Scout", DateTime(2026, 4, 13), DateTime(2026, 4, 17));
      for (var index = 0; index < 40; index++) {
        await harness.seedTask("Task $index", DateTime(2026, 4, 14), DateTime(2026, 4, 18));
      }
      await harness.seedTask("Old", DateTime(2026, 1, 20), DateTime(2026, 1, 21));
      await harness.seedTask("Far", DateTime(2027, 2), DateTime(2027, 2, 2));
    });
    return first;
  }

  /// Put two fingers [half] pixels either side of [centre].
  Future<(TestGesture, TestGesture)> fingers(
    WidgetTester tester,
    Offset centre, [
    double half = 40,
  ]) async {
    final first = await tester.startGesture(centre - Offset(half, 0), pointer: 11);
    await tester.pump(const Duration(milliseconds: 20));
    final second = await tester.startGesture(centre + Offset(half, 0), pointer: 12);
    await tester.pump(const Duration(milliseconds: 20));
    return (first, second);
  }

  /// Spread the two fingers apart to [half] either side of [centre], in steps.
  Future<void> spread(
    WidgetTester tester,
    (TestGesture, TestGesture) pair,
    Offset centre,
    double half,
  ) async {
    for (var step = 1; step <= 4; step++) {
      final at = 40 + (half - 40) * step / 4;
      await pair.$1.moveTo(centre - Offset(at, 0));
      await pair.$2.moveTo(centre + Offset(at, 0));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  modeTest("a pinch zooms around the fingers, and is remembered as it ends", (tester) async {
    await seedPlan(tester);
    await harness.mount(tester);
    final centre = tester.getCenter(daysFinder);
    final before = dayAt(tester, centre.dx);
    final rows = rowsOf(tester).offset;

    final pair = await fingers(tester, centre);
    await spread(tester, pair, centre, 60);

    expect(dayWidthOf(tester), closeTo(33, 0.5));
    expect(dayAt(tester, centre.dx), closeTo(before, 0.1));
    expect(rowsOf(tester).offset, rows);
    expect(await storedOf(tester), -1);

    await pair.$1.up();
    await pair.$2.up();
    await settle(tester);
    expect(await storedOf(tester), closeTo(33, 0.5));
    expect(dayWidthOf(tester), closeTo(33, 0.5));
  });

  modeTest("a pinch takes over a scroll the first finger started", (tester) async {
    await seedPlan(tester);
    await harness.mount(tester);
    final centre = tester.getCenter(daysFinder);

    final first = await tester.startGesture(centre - const Offset(40, 0), pointer: 11);
    for (var step = 1; step <= 4; step++) {
      await first.moveBy(const Offset(-10, -10));
      await tester.pump(const Duration(milliseconds: 20));
    }
    final at = centre - const Offset(80, 40);
    final middle = Offset((at.dx + centre.dx + 40) / 2, centre.dy);
    final second = await tester.startGesture(centre + const Offset(40, 0), pointer: 12);
    await tester.pump(const Duration(milliseconds: 20));
    final before = dayAt(tester, middle.dx);
    final rows = rowsOf(tester).offset;
    for (var step = 1; step <= 4; step++) {
      await first.moveBy(const Offset(-10, -15));
      await second.moveBy(const Offset(10, -15));
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(dayWidthOf(tester), greaterThan(26));
    expect(dayAt(tester, middle.dx), closeTo(before, 0.3));
    expect(rowsOf(tester).offset, rows);
    await first.up();
    await second.up();
    await settle(tester);
    expect(dayAt(tester, middle.dx), closeTo(before, 0.3));
  });

  modeTest("a second finger cancels the long press pending under the first", (tester) async {
    final scout = await seedPlan(tester);
    await harness.mount(tester);
    final at = tester.getCenter(zoneOf(scout));

    final first = await tester.startGesture(at, pointer: 11);
    await tester.pump(const Duration(milliseconds: 100));
    final second = await tester.startGesture(at + const Offset(80, 60), pointer: 12);
    await tester.pump(const Duration(seconds: 1));
    await second.moveBy(const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(find.textContaining("→"), findsNothing);
    expect(dayWidthOf(tester), greaterThan(22));
    await first.up();
    await second.up();
    await settle(tester);
  });

  modeTest("a second finger starts no pinch once a bar is held", (tester) async {
    final scout = await seedPlan(tester);
    await harness.mount(tester);
    final at = tester.getCenter(zoneOf(scout));

    final first = await tester.startGesture(at, pointer: 11);
    await tester.pump(const Duration(seconds: 1));
    final second = await tester.startGesture(at + const Offset(80, 60), pointer: 12);
    await second.moveBy(const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(dayWidthOf(tester), 22);
    expect(find.textContaining("→"), findsOneWidget);
    await second.up();
    await first.cancel();
    await settle(tester);
  });

  modeTest("nothing jumps when a pinch ends with one finger left", (tester) async {
    await seedPlan(tester);
    await harness.mount(tester);
    final centre = tester.getCenter(daysFinder);
    final pair = await fingers(tester, centre);
    await spread(tester, pair, centre, 80);
    await pair.$2.up();
    await tester.pump();
    final offset = daysOf(tester).offset;
    final rows = rowsOf(tester).offset;
    final width = dayWidthOf(tester);

    for (var step = 1; step <= 4; step++) {
      await pair.$1.moveBy(const Offset(-30, -30));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await pair.$1.up();
    await settle(tester);

    expect(daysOf(tester).offset, closeTo(offset, 0.01));
    expect(rowsOf(tester).offset, rows);
    expect(dayWidthOf(tester), width);
  });

  modeTest("Ctrl and the wheel zoom around the pointer without scrolling the rows", (tester) async {
    await seedPlan(tester);
    await harness.mount(tester);
    final at = tester.getCenter(daysFinder) + const Offset(100, 0);
    final before = dayAt(tester, at.dx);
    final rows = rowsOf(tester).offset;
    final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(at);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    expect(dayWidthOf(tester), closeTo(22 * 1.25, 0.01));
    expect(dayAt(tester, at.dx), closeTo(before, 0.1));
    expect(rowsOf(tester).offset, rows);

    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(await storedOf(tester), closeTo(22 * 1.25, 0.01));
  });

  modeTest("a trackpad pinch zooms, and a trackpad scroll still scrolls", (tester) async {
    await seedPlan(tester);
    await harness.mount(tester);
    final centre = tester.getCenter(daysFinder);
    final offset = daysOf(tester).offset;

    final scroll = await tester.createGesture(kind: PointerDeviceKind.trackpad, pointer: 21);
    await scroll.panZoomStart(centre);
    for (var step = 1; step <= 5; step++) {
      await scroll.panZoomUpdate(centre, pan: Offset(-30.0 * step, 0));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await scroll.panZoomEnd();
    await tester.pumpAndSettle();
    expect(daysOf(tester).offset, greaterThan(offset + 50));
    expect(dayWidthOf(tester), 22);

    final before = dayAt(tester, centre.dx);
    final pinch = await tester.createGesture(kind: PointerDeviceKind.trackpad, pointer: 22);
    await pinch.panZoomStart(centre);
    await pinch.panZoomUpdate(centre, scale: 1.2);
    await pinch.panZoomUpdate(centre, scale: 1.5);
    await tester.pump(const Duration(milliseconds: 20));
    expect(dayWidthOf(tester), closeTo(33, 0.01));
    expect(dayAt(tester, centre.dx), closeTo(before, 0.1));
    await pinch.panZoomEnd();
    await settle(tester);
    expect(await storedOf(tester), closeTo(33, 0.01));
  });

  /// The value the header's switch of widths highlights.
  Object? highlighted(WidgetTester tester, Tr tr) => tester
      .widget<OcptViewSwitch<dynamic>>(
        find
            .ancestor(
              of: find.text(tr.productionZoomWeeks),
              matching: find.byWidgetPredicate((widget) => widget is OcptViewSwitch),
            )
            .first,
      )
      .value;

  modeTest("the buttons zoom around the centre, up to the limits", (tester) async {
    await seedPlan(tester);
    final tr = await harness.mount(tester);
    final centre = tester.getCenter(daysFinder).dx;
    final before = dayAt(tester, centre);
    expect(highlighted(tester, tr), isNotNull);

    await tester.tap(find.byTooltip(tr.productionZoomInAction));
    await settle(tester);
    expect(dayWidthOf(tester), closeTo(27.5, 0.01));
    expect(dayAt(tester, centre), closeTo(before, 0.1));
    expect(highlighted(tester, tr), isNull);

    Finder button(String tooltip) =>
        find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton));
    for (var turn = 0; turn < 10; turn++) {
      await tester.tap(find.byTooltip(tr.productionZoomInAction));
      await settle(tester);
    }
    expect(dayWidthOf(tester), 60);
    expect(tester.widget<IconButton>(button(tr.productionZoomInAction)).onPressed, isNull);

    await tester.tap(find.text(tr.productionZoomMonths));
    await settle(tester);
    expect(dayWidthOf(tester), 7);
    for (var turn = 0; turn < 10; turn++) {
      await tester.tap(find.byTooltip(tr.productionZoomOutAction));
      await settle(tester);
    }
    expect(dayWidthOf(tester), 2.5);
    expect(tester.widget<IconButton>(button(tr.productionZoomOutAction)).onPressed, isNull);
  });

  modeTest("a phone has no zoom buttons", (tester) async {
    await seedPlan(tester);
    final tr = await harness.mount(tester, size: const Size(390, 844));

    expect(find.byTooltip(tr.productionZoomInAction), findsNothing);
    expect(find.byTooltip(tr.productionZoomOutAction), findsNothing);
  });

  for (final width in [2.5, 4.0, 7.0, 22.0, 60.0]) {
    for (final locale in const [Locale("en", "GB"), Locale("fr")]) {
      for (final size in const [Size(390, 844), Size(1400, 900)]) {
        modeTest("nothing overflows at $width px a day, ${size.width}, $locale", (tester) async {
          await harness.propertiesManager.productionDayWidth.store(width);
          await seedPlan(tester);
          await harness.mount(tester, size: size, textScale: 2, locale: locale);

          expect(tester.takeException(), isNull);
          expect(dayWidthOf(tester), width);
        });
      }
    }
  }

  modeTest("a stored width out of range is brought within it", (tester) async {
    await harness.propertiesManager.productionDayWidth.store(500);
    await seedPlan(tester);
    await harness.mount(tester);

    expect(dayWidthOf(tester), 60);
  });

  modeTest("a stored width that is no number falls back to the weeks", (tester) async {
    await tester.runAsync(
      () => SharedPreferencesAsyncPlatform.instance!.setString(
        "PRODUCTION_DAY_WIDTH",
        "wide",
        const SharedPreferencesOptions(),
      ),
    );
    await seedPlan(tester);
    await harness.mount(tester);

    expect(dayWidthOf(tester), 22);
  });
}
