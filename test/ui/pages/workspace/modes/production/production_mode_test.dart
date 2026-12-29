// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_floating_add_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// Wrap [child] as the workspace page does, at the text scale [textScale].
Widget _wrap(Widget child, double textScale) => MaterialApp(
  theme: ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: BlocProvider<OcptWorkspaceBloc>(
    create: (context) => OcptWorkspaceBloc(),
    child: Scaffold(body: child),
  ),
);

/// Run the tests of the production mode.
void main() {
  final harness = ProductionHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the mode on a surface of [size], today being 12 April 2026.
  Future<Tr> mount(
    WidgetTester tester, {
    Size size = const Size(1400, 900),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(OcptProductionMode(now: () => DateTime(2026, 4, 12, 10)), textScale),
    );
    await tester.pumpAndSettle();
    return Tr.of(tester.element(find.byType(OcptProductionMode)));
  }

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

  testWidgets("an empty plan offers both creations, and a creation is selected", (tester) async {
    final tr = await mount(tester);

    expect(find.text(tr.productionEmptyMessage), findsOneWidget);
    await tester.tap(find.text(tr.productionEmptyTaskAction));
    await tester.pumpAndSettle();

    expect((await harness.readPlan()).tasks.single.title, tr.productionDefaultTaskName);
    expect(find.text(tr.productionEmptyMessage), findsNothing);
    expect(find.text(tr.productionDefaultTaskName), findsWidgets);
    expect(find.text(tr.productionRightDockInspectorTabLabel), findsOneWidget);
  });

  testWidgets("the New button offers a milestone", (tester) async {
    final tr = await mount(tester);

    await tester.tap(find.text(tr.productionNewAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewMilestoneAction));
    await tester.pumpAndSettle();

    expect((await harness.readPlan()).milestones.single.name, tr.productionDefaultMilestoneName);
  });

  testWidgets("the status bar counts and names the next milestone", (tester) async {
    await seedPlan();
    final tr = await mount(tester);

    expect(find.textContaining(tr.productionStatsLate(1), findRichText: true), findsOneWidget);
    expect(find.textContaining(tr.productionStatsTasks(1), findRichText: true), findsOneWidget);
  });

  testWidgets("a read-only preview offers no creation", (tester) async {
    await tester.runAsync(() async {
      final version = await harness.projectsManager
          .createProjectVersion(name: "First", note: "")
          .valueOrFail;
      final preview = await harness.projectsManager.previewVersion(version.id);
      expect(preview.status.isSuccess, isTrue);
    });
    expect(harness.projectsManager.currentProject!.isReadOnly, isTrue);

    final tr = await mount(tester);

    expect(find.text(tr.productionNewAction), findsNothing);
    expect(find.text(tr.productionEmptyTaskAction), findsNothing);
    expect(find.text(tr.productionEmptyMilestoneAction), findsNothing);
  });

  testWidgets("a compact width creates through the floating button", (tester) async {
    await seedPlan();
    final tr = await mount(tester, size: const Size(700, 900));

    expect(find.byType(FloatingActionButton), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.productionNewTaskAction));
    await tester.pumpAndSettle();

    expect((await harness.readPlan()).tasks, hasLength(2));
    expect(find.byType(OcptWorkspaceFloatingAddButton), findsOneWidget);
  });

  for (final scale in const [1.0, 1.6]) {
    testWidgets("nothing overflows on a phone, text scaled $scale", (tester) async {
      await seedPlan();
      final tr = await mount(tester, size: const Size(390, 844), textScale: scale);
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
