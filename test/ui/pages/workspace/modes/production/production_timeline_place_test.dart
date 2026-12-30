// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_centre.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// Run the tests of the place the production timeline comes back to.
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

  /// The horizontal scroll of the days.
  ScrollController daysOf(WidgetTester tester) => tester
      .widget<SingleChildScrollView>(find.byKey(const Key("production-timeline-days")))
      .controller!;

  /// The vertical scroll of the names.
  ScrollController namesOf(WidgetTester tester) =>
      tester.widget<ListView>(find.byKey(const Key("production-timeline-labels"))).controller!;

  /// The bloc of the mode.
  OcptProductionBloc blocOf(WidgetTester tester) =>
      tester.element(find.byType(OcptProductionCentre)).read<OcptProductionBloc>();

  /// The bar of the row [rowId].
  Finder barOf(String rowId) => find.byWidgetPredicate(
    (widget) => widget is OcptProductionTimelineBar && widget.rowId == rowId,
  );

  /// Have the mode read the plan again.
  Future<void> reloadPlan(WidgetTester tester) async {
    final bloc = blocOf(tester);
    unawaited(bloc.reload({OcptProductionReloadScope.plan}));
    await settle(tester);
  }

  /// Show the board.
  Future<void> showBoard(WidgetTester tester, Tr tr) async {
    await tester.tap(find.text(tr.productionViewBoard));
    await settle(tester);
  }

  /// Show the timeline.
  Future<void> showTimeline(WidgetTester tester, Tr tr) async {
    await tester.tap(find.text(tr.productionViewTimeline));
    await settle(tester);
  }

  /// Seed sixty tasks, and a milestone after them, and return the milestone's id.
  Future<String> seedMany(WidgetTester tester) async {
    late final String milestoneId;
    await tester.runAsync(() async {
      final first = await harness.seedMilestone("First", DateTime(2026, 4, 30));
      for (var index = 0; index < 60; index++) {
        await harness.seedTask(
          "Task $index",
          DateTime(2026, 4, 13),
          DateTime(2026, 4, 17),
          milestoneId: first,
        );
      }
      await harness.seedTask("Far", DateTime(2026, 8), DateTime(2026, 8, 2));
      milestoneId = await harness.seedMilestone("Last", DateTime(2026, 9, 20));
    });
    return milestoneId;
  }

  modeTest("coming back from the board shows the same days and rows", (tester) async {
    await seedMany(tester);
    final tr = await harness.mount(tester);
    daysOf(tester).jumpTo(1234.5);
    namesOf(tester).jumpTo(640);
    await tester.pumpAndSettle();

    await showBoard(tester, tr);
    await showTimeline(tester, tr);

    expect(daysOf(tester).offset, closeTo(1234.5, 0.01));
    expect(namesOf(tester).offset, 640);
  });

  modeTest("a window that crosses the compact width shows the same days and rows", (tester) async {
    await seedMany(tester);
    await harness.mount(tester);
    daysOf(tester).jumpTo(1234.5);
    namesOf(tester).jumpTo(640);
    await tester.pumpAndSettle();

    for (final size in const [Size(700, 900), Size(1400, 900)]) {
      tester.view.physicalSize = size;
      await settle(tester);

      expect(daysOf(tester).offset, closeTo(1234.5, 0.01));
      expect(namesOf(tester).offset, 640);
    }
  });

  modeTest("a selection already answered moves nothing on coming back", (tester) async {
    await seedMany(tester);
    final tr = await harness.mount(tester);
    await tester.tap(find.text(tr.productionNewAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewTaskAction));
    await settle(tester);
    daysOf(tester).jumpTo(0);
    namesOf(tester).jumpTo(0);
    await tester.pumpAndSettle();

    await showBoard(tester, tr);
    await showTimeline(tester, tr);

    expect(daysOf(tester).offset, 0);
    expect(namesOf(tester).offset, 0);
  });

  modeTest("a task created on the board moves nothing on coming back", (tester) async {
    await seedMany(tester);
    final tr = await harness.mount(tester);
    daysOf(tester).jumpTo(0);
    await tester.pumpAndSettle();
    await showBoard(tester, tr);

    await tester.tap(find.text(tr.productionNewAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewTaskAction));
    await settle(tester);
    await showTimeline(tester, tr);

    expect(daysOf(tester).offset, 0);
    expect(namesOf(tester).offset, 0);
  });

  modeTest("a milestone revealed from the board is brought into view", (tester) async {
    final milestoneId = await seedMany(tester);
    final tr = await harness.mount(tester);
    daysOf(tester).jumpTo(0);
    await tester.pumpAndSettle();
    await showBoard(tester, tr);

    blocOf(tester).add(
      OcptProductionObjectRevealedEvent(selection: OcptProductionMilestoneSelection(milestoneId)),
    );
    await settle(tester);

    expect(namesOf(tester).offset, greaterThan(0));
    expect(
      find
          .descendant(of: barOf(milestoneId), matching: find.byKey(const ValueKey("bar")))
          .hitTestable(),
      findsOneWidget,
    );
  });

  modeTest("a request to show a milestone is answered at the first opening", (tester) async {
    final milestoneId = await seedMany(tester);
    await harness.propertiesManager.productionLastView.store(OcptProductionView.board);

    await harness.mount(
      tester,
      reveal: OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: "milestones",
          rowId: milestoneId,
          conflictId: "c-1",
          mode: OcptWorkspaceMode.production,
          steps: [OcptPlaceStep(tableName: "milestones", rowId: milestoneId)],
        ),
      ),
    );
    await settle(tester);

    expect(namesOf(tester).offset, greaterThan(0));
  });

  modeTest("Today still brings today back after coming back", (tester) async {
    await seedMany(tester);
    final tr = await harness.mount(tester);
    final today = daysOf(tester).offset;
    daysOf(tester).jumpTo(0);
    await tester.pumpAndSettle();
    await showBoard(tester, tr);
    await showTimeline(tester, tr);

    await tester.tap(find.text(tr.productionTodayAction).first);
    await tester.pumpAndSettle();

    expect(daysOf(tester).offset, closeTo(today, 1));
  });

  modeTest("an axis grown meanwhile keeps the day at the left edge", (tester) async {
    await seedMany(tester);
    final tr = await harness.mount(tester);
    daysOf(tester).jumpTo(220);
    await tester.pumpAndSettle();
    await showBoard(tester, tr);
    await tester.runAsync(
      () => harness.seedTask("Early", DateTime(2026, 3, 10), DateTime(2026, 3, 11)),
    );
    await reloadPlan(tester);

    await showTimeline(tester, tr);

    // March has 31 days of 22 pixels.
    expect(daysOf(tester).offset, closeTo(220 + 31 * 22, 0.01));
  });

  modeTest("rows fewer than before are clamped", (tester) async {
    await seedMany(tester);
    final tr = await harness.mount(tester);
    namesOf(tester).jumpTo(namesOf(tester).position.maxScrollExtent);
    await tester.pumpAndSettle();
    await showBoard(tester, tr);
    await tester.runAsync(() async {
      final plan = await harness.readPlan();
      for (final task in plan.tasks.skip(5)) {
        await harness.projectsManager.productionService
            .deleteTask(database: harness.database, taskId: task.id)
            .okOrFail;
      }
    });
    await reloadPlan(tester);

    await showTimeline(tester, tr);

    expect(namesOf(tester).offset, namesOf(tester).position.maxScrollExtent);
  });
}
