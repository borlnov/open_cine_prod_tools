// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_floating_add_button.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// Run the tests of the production mode.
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

  /// Seed a plan with long names, a late task and a person.
  Future<void> seedPlan() async {
    final milestoneId = await harness.seedMilestone(
      "A milestone with a name far too long to hold on one line of a phone",
      DateTime(2026, 5),
    );
    await harness.seedTask(
      "A task with a title far too long to hold on one line of a phone screen",
      DateTime(2026, 4),
      DateTime(2026, 4, 11),
      milestoneId: milestoneId,
    );
  }

  modeTest("an empty plan offers both creations, and a creation is selected", (tester) async {
    final tr = await harness.mount(tester);

    expect(find.text(tr.productionEmptyMessage), findsOneWidget);
    await tester.tap(find.text(tr.productionEmptyTaskAction));
    await tester.pumpAndSettle();

    expect((await harness.readPlan()).tasks.single.title, tr.productionDefaultTaskName);
    expect(find.text(tr.productionEmptyMessage), findsNothing);
    expect(find.text(tr.productionDefaultTaskName), findsWidgets);
    expect(find.text(tr.productionRightDockInspectorTabLabel), findsOneWidget);
  });

  modeTest("the New button offers a milestone", (tester) async {
    final tr = await harness.mount(tester);

    await tester.tap(find.text(tr.productionNewAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewMilestoneAction));
    await tester.pumpAndSettle();

    expect((await harness.readPlan()).milestones.single.name, tr.productionDefaultMilestoneName);
  });

  modeTest("the status bar counts and names the next milestone", (tester) async {
    await seedPlan();
    final tr = await harness.mount(tester);

    expect(find.textContaining(tr.productionStatsLate(1), findRichText: true), findsOneWidget);
    expect(find.textContaining(tr.productionStatsTasks(1), findRichText: true), findsOneWidget);
    final next = tr.productionStatsNextMilestone(
      19,
      "A milestone with a name far too long to hold on one line of a phone",
    );
    expect(find.textContaining(next, findRichText: true), findsOneWidget);
  });

  modeTest("a read-only preview offers no creation", (tester) async {
    await tester.runAsync(() async {
      final version = await harness.projectsManager
          .createProjectVersion(name: "First", note: "")
          .valueOrFail;
      final preview = await harness.projectsManager.previewVersion(version.id);
      expect(preview.status.isSuccess, isTrue);
    });
    expect(harness.projectsManager.currentProject!.isReadOnly, isTrue);

    final tr = await harness.mount(tester);

    expect(find.text(tr.productionNewAction), findsNothing);
    expect(find.text(tr.productionEmptyTaskAction), findsNothing);
    expect(find.text(tr.productionEmptyMilestoneAction), findsNothing);
  });

  modeTest("a compact width creates through the floating button", (tester) async {
    await seedPlan();
    final tr = await harness.mount(tester, size: const Size(700, 900));

    expect(find.byType(FloatingActionButton), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewTaskAction));
    await tester.pumpAndSettle();

    expect((await harness.readPlan()).tasks, hasLength(2));
    expect(find.byType(OcptWorkspaceFloatingAddButton), findsOneWidget);
  });

  for (final scale in const [1.0, 1.6]) {
    modeTest("nothing overflows on a phone, text scaled $scale", (tester) async {
      await seedPlan();
      final tr = await harness.mount(tester, size: const Size(390, 844), textScale: scale);
      // A RenderFlex overflow raises through the framework, which fails the test here.
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(tr.productionViewBoard));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining("A task with a title", findRichText: true).first);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key("workspace-sheet")), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
