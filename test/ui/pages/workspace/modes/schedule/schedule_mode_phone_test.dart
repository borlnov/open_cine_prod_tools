// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_left_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_right_dock.dart';

import 'schedule_mode_scenarios_test_doubles.dart';

/// Run the tests of the schedule mode on a phone.
void main() {
  final harness = ScheduleScenarioHarness();
  const phone = Size(390, 844);
  final list = find.byType(OcptScheduleLeftDock);

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("a day picked in the list shows the schedule", (tester) async {
    await harness.seedDay(DateTime(2027, 3, 8));
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));
    expect(list, findsOneWidget);

    await harness.tap(tester, harness.inLeftDock("D1"));

    expect(tester.takeException(), isNull);
    expect(list, findsNothing);
  });

  testWidgets("a day created from the list shows the schedule", (tester) async {
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));

    await harness.tap(tester, find.byTooltip(tr.scheduleNewDayAction));
    await harness.tap(tester, find.text("OK"));

    expect(list, findsNothing);
    expect((await harness.readSchedule()).days, hasLength(1));
  });

  testWidgets("a day confirmed after the window was widened is still created", (tester) async {
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));
    await harness.tap(tester, find.byTooltip(tr.scheduleNewDayAction));

    tester.view.physicalSize = const Size(1200, 844);
    await tester.pumpAndSettle();
    await harness.tap(tester, find.text("OK"));

    expect(tester.takeException(), isNull);
    expect(list, findsOneWidget);
    expect((await harness.readSchedule()).days, hasLength(1));
  });

  testWidgets("the menu of a day leaves the list open", (tester) async {
    await harness.seedDay(DateTime(2027, 3, 8));
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));

    await harness.tap(
      tester,
      find.descendant(
        of: list,
        matching: find.byWidgetPredicate((widget) => widget is PopupMenuButton),
      ),
    );
    await harness.tap(tester, find.text(tr.scheduleChangeDayDateAction));
    await harness.tap(tester, find.text("OK"));

    expect(list, findsOneWidget);
  });

  testWidgets("a shot still to place, picked in the list, shows the inspector in its place", (
    tester,
  ) async {
    await harness.seedShots(1);
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));

    await harness.tap(tester, harness.inLeftDock("1/1"));

    expect(tester.takeException(), isNull);
    expect(list, findsNothing);
    expect(find.byType(OcptScheduleRightDock), findsOneWidget);
    // Opened by a selection: the lower half, the day staying in view above.
    expect(tester.getSize(find.byKey(const Key("workspace-sheet"))).height, lessThan(844 / 2));
  });
}
