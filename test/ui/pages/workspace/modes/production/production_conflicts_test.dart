// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_consistency_report.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_label.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_consistency_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../widgets/ocpt_conflicts_test_doubles.dart';
import '../../widgets/ocpt_consistency_test_doubles.dart';
import 'production_test_doubles.dart';

/// Run the tests of the conflicts and the alerts in the production mode.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final harness = ProductionHarness();
  late StubConflictsBloc conflicts;
  late StubConsistencyBloc consistency;
  late String milestoneId;
  late String taskId;
  late String personId;

  setUpAll(harness.setUpAll);
  setUp(() async {
    await harness.setUp();
    conflicts = StubConflictsBloc();
    consistency = StubConsistencyBloc();
    milestoneId = await harness.seedMilestone("Shooting", DateTime(2026, 5));
    taskId = await harness.seedTask(
      "Book the van",
      DateTime(2026, 4, 10),
      DateTime(2026, 4, 20),
      milestoneId: milestoneId,
    );
    personId = await harness.seedPerson("Anne");
  });
  tearDown(() async {
    await conflicts.close();
    await consistency.close();
    await harness.tearDown();
  });

  /// Put the two stubs above [mode], as the workspace page does with the real blocs.
  Widget provided(Widget mode) => MultiBlocProvider(
    providers: [
      BlocProvider<OcptConflictsBloc>.value(value: conflicts),
      BlocProvider<OcptConsistencyBloc>.value(value: consistency),
    ],
    child: mode,
  );

  /// Run [body] as a widget test that takes the mode down once done.
  void modeTest(String description, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(description, (tester) async {
        await body(tester);
        await harness.leave(tester);
      });

  OcptProductionBloc blocOf(WidgetTester tester) =>
      tester.element(find.byType(OcptWorkspaceShell)).read<OcptProductionBloc>();

  OcptProductionState stateOf(WidgetTester tester) => blocOf(tester).state;

  Future<Tr> mount(WidgetTester tester, {Size size = const Size(1400, 900)}) =>
      harness.mount(tester, size: size, around: provided);

  Future<void> send(WidgetTester tester, OcptProductionEvent event) async {
    blocOf(tester).add(event);
    await tester.pumpAndSettle();
  }

  /// The conflicts about the description of the task and the name of the milestone.
  OcptConflictsState cards({int tabRequestEpoch = 0}) => testConflictsState(
    places: {
      'tasks/$taskId': OcptObjectPlace(
        tableName: 'tasks',
        rowId: taskId,
        steps: [
          OcptPlaceStep(tableName: 'milestones', rowId: milestoneId, text: 'Shooting'),
          OcptPlaceStep(tableName: 'tasks', rowId: taskId, text: 'Book the van'),
        ],
      ),
    },
    fieldRows: [
      testFieldRow(
        table: 'tasks',
        rowId: taskId,
        column: 'description',
        mode: OcptWorkspaceMode.production,
      ),
    ],
  ).copyWith(tabRequestEpoch: tabRequestEpoch);

  /// The alert about the task, its dates crossed.
  OcptConsistencyState alert({bool isPaired = true}) => OcptConsistencyState(
    report: OcptConsistencyReport(
      fingerprint: 'fp',
      isPaired: isPaired,
      alerts: [
        testAlert(OcptConsistencyRule.windowEndsBeforeStart, [('tasks', taskId)]),
      ],
      places: {'tasks/$taskId': testPlace('tasks', taskId, 'Book the van')},
      // The dates as the project file stores them.
      details: {
        'tasks/$taskId': const OcptConsistencyRowDetail(
          creatorDeviceId: '',
          fields: {'start': '2026-04-18T00:00:00.000', 'end': '2026-04-15T00:00:00.000'},
        ),
      },
    ),
    deviceNames: const {},
    ownDeviceId: 'device-own',
    isReadOnly: false,
  );

  OcptRightDockTabLabel tabLabel(WidgetTester tester, String label) => tester
      .widgetList<OcptRightDockTabLabel>(find.byType(OcptRightDockTabLabel))
      .singleWhere((tab) => tab.label == label);

  modeTest("the conflicts tab counts the open cards, and no alerts tab shows alone", (
    tester,
  ) async {
    conflicts.seed(cards());
    final tr = await mount(tester);
    await send(tester, OcptProductionTaskSelectedEvent(taskId: taskId));

    expect(tabLabel(tester, tr.conflictsDockTabLabel).badgeCount, 1);
    expect(find.text(tr.consistencyDockTabLabel), findsNothing);

    await tester.tap(find.text(tr.conflictsDockTabLabel));
    await tester.pumpAndSettle();
    expect(find.byType(OcptConflictsPanel), findsOneWidget);
  });

  modeTest("a shared project offers the alerts, which say the task and both dates", (tester) async {
    consistency.seed(alert());
    final tr = await mount(tester);
    await send(tester, OcptProductionTaskSelectedEvent(taskId: taskId));

    expect(tabLabel(tester, tr.consistencyDockTabLabel).neutralBadgeCount, 1);
    await tester.tap(find.text(tr.consistencyDockTabLabel));
    await tester.pumpAndSettle();

    expect(find.byType(OcptConsistencyPanel), findsOneWidget);
    final sentence = find.textContaining("Book the van");
    expect(sentence, findsWidgets);
    expect(find.textContaining("18 Apr 2026"), findsOneWidget);
    expect(find.textContaining("15 Apr 2026"), findsOneWidget);
  });

  modeTest("selecting an alert opens the sheet of its task", (tester) async {
    consistency.seed(alert());
    final tr = await mount(tester);
    await send(
      tester,
      const OcptProductionRightDockTabSelectedEvent(tab: OcptProductionRightDockTab.alerts),
    );

    await tester.tap(find.text(tr.consistencyActionView));
    await tester.pumpAndSettle();

    expect(stateOf(tester).selection, OcptProductionTaskSelection(taskId));
    expect(stateOf(tester).rightDockTab, OcptProductionRightDockTab.inspector);
  });

  modeTest("a remembered tab that is not offered leaves no empty dock", (tester) async {
    await harness.propertiesManager.productionLastRightDockTab.store(
      OcptProductionRightDockTab.alerts,
    );
    consistency.seed(alert(isPaired: false));
    final tr = await mount(tester);

    await send(tester, const OcptProductionRightDockToggledEvent());

    expect(find.text(tr.productionInspectorEmptyMessage), findsOneWidget);
    expect(tabLabel(tester, tr.productionRightDockInspectorTabLabel).isActive, isTrue);
  });

  modeTest("the conflicts tab opens when it is asked for", (tester) async {
    conflicts.seed(cards());
    await mount(tester);

    conflicts.seed(cards(tabRequestEpoch: 1));
    await tester.pumpAndSettle();

    expect(find.byType(OcptConflictsPanel), findsOneWidget);
  });

  modeTest("the rows, the bar and the sheet mark a task in conflict", (tester) async {
    conflicts.seed(cards());
    final tr = await mount(tester);
    final words = tr.conflictRowMarkTooltip(1);

    for (final row in tester.widgetList(find.byType(OcptProductionTimelineLabel))) {
      expect(
        find.descendant(of: find.byWidget(row), matching: find.byTooltip(words)),
        findsOneWidget,
      );
    }
    expect(find.bySemanticsLabel(RegExp(".*Book the van.*$words")), findsOneWidget);

    await send(tester, OcptProductionTaskSelectedEvent(taskId: taskId));
    expect(
      find.descendant(
        of: find.byType(OcptConflictInspectorGroup),
        matching: find.text(tr.conflictInspectorGroupObjectTitle(1)),
      ),
      findsOneWidget,
    );
    final label = tester.widget<Text>(find.text(tr.productionDescriptionLabel.toUpperCase()));
    expect(label.style!.color, ocptWarningColor(tester.element(find.byWidget(label))));

    await send(tester, const OcptProductionViewSelectedEvent(view: OcptProductionView.board));
    expect(
      find.descendant(of: find.byType(OcptProductionBoardCard), matching: find.byTooltip(words)),
      findsOneWidget,
    );
  });

  modeTest("a row without a conflict carries no mark", (tester) async {
    await mount(tester);

    expect(
      find.descendant(of: find.byType(OcptConflictRowMark), matching: find.byType(Tooltip)),
      findsNothing,
    );
  });

  OcptObjectRevealRequest requestOf(String table, String rowId) => OcptObjectRevealRequest(
    request: OcptConflictGoToRequest(
      tableName: table,
      rowId: rowId,
      conflictId: 'c-$rowId',
      mode: OcptWorkspaceMode.production,
      steps: [OcptPlaceStep(tableName: table, rowId: rowId)],
    ),
  );

  modeTest("going to a conflict unfolds the group and lifts the filter, the title unfocused", (
    tester,
  ) async {
    final other = await harness.seedTask("Another", DateTime(2026, 4), DateTime(2026, 4, 2));
    await harness.projectsManager.productionService
        .assignPerson(database: harness.database, taskId: other, personId: personId)
        .okOrFail;
    final tr = await mount(tester);
    await tester.tap(find.byTooltip(tr.productionTimelineFoldTooltip("Shooting")));
    await tester.pumpAndSettle();
    await send(
      tester,
      OcptProductionFilterSelectedEvent(filter: OcptProductionAssigneeFilter(personId)),
    );
    expect(find.text("Book the van"), findsNothing);

    await harness.mount(tester, around: provided, reveal: requestOf('tasks', taskId));

    expect(stateOf(tester).selection, OcptProductionTaskSelection(taskId));
    expect(stateOf(tester).filter, const OcptProductionEveryoneFilter());
    expect(
      find.descendant(
        of: find.byType(OcptProductionTimelineLabel),
        matching: find.text("Book the van"),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widgetList<EditableText>(find.byType(EditableText))
          .any((field) => field.focusNode.hasFocus),
      isFalse,
    );
  });

  modeTest("going to a conflict of a task keeps the board and shows its card", (tester) async {
    for (var index = 0; index < 20; index++) {
      await harness.seedTask("Before $index", DateTime(2026, 4), DateTime(2026, 4, 2));
    }
    await harness.propertiesManager.productionLastView.store(OcptProductionView.board);
    await mount(tester);
    expect(find.text("Book the van"), findsNothing);

    await harness.mount(tester, around: provided, reveal: requestOf('tasks', taskId));

    expect(stateOf(tester).view, OcptProductionView.board);
    expect(find.text("Book the van"), findsWidgets);
  });

  modeTest("going to a milestone from the board shows the timeline", (tester) async {
    await harness.propertiesManager.productionLastView.store(OcptProductionView.board);
    await mount(tester);

    await harness.mount(tester, around: provided, reveal: requestOf('milestones', milestoneId));

    expect(stateOf(tester).view, OcptProductionView.timeline);
    expect(stateOf(tester).selection, OcptProductionMilestoneSelection(milestoneId));
  });

  for (final locale in const [Locale("en", "GB"), Locale("fr")]) {
    modeTest("nothing overflows on a phone with a conflict and an alert, in $locale", (
      tester,
    ) async {
      await harness.projectsManager.productionService
          .assignPerson(database: harness.database, taskId: taskId, personId: personId)
          .okOrFail;
      conflicts.seed(cards());
      consistency.seed(alert());
      await harness.mount(
        tester,
        size: const Size(390, 844),
        textScale: 1.6,
        locale: locale,
        around: provided,
      );

      await send(tester, OcptProductionTaskSelectedEvent(taskId: taskId));
      for (final tab in const [
        OcptProductionRightDockTab.conflicts,
        OcptProductionRightDockTab.alerts,
      ]) {
        await send(tester, OcptProductionRightDockTabSelectedEvent(tab: tab));
      }
      await send(tester, const OcptProductionRightDockClosedEvent());
      await send(tester, const OcptProductionViewSelectedEvent(view: OcptProductionView.board));
      await send(tester, OcptProductionMilestoneSelectedEvent(milestoneId: milestoneId));

      expect(tester.takeException(), isNull);
    });
  }

  modeTest("a task's status is marked while a conflict is about it", (tester) async {
    conflicts.seed(
      testConflictsState(
        fieldRows: [
          testFieldRow(
            table: 'tasks',
            rowId: taskId,
            column: 'status',
            winner: OcptTaskStatus.done.name,
            loser: OcptTaskStatus.toDo.name,
            mode: OcptWorkspaceMode.production,
          ),
        ],
      ),
    );
    await mount(tester);
    await send(tester, OcptProductionTaskSelectedEvent(taskId: taskId));

    final warning = ocptWarningColor(tester.element(find.byType(OcptWorkspaceShell)));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.position == DecorationPosition.foreground &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).border?.top.color == warning,
      ),
      findsOneWidget,
    );
  });

  modeTest("the sheet of a milestone says the conflicts its row marks", (tester) async {
    conflicts.seed(cards());
    final tr = await mount(tester);

    await send(tester, OcptProductionMilestoneSelectedEvent(milestoneId: milestoneId));

    expect(
      find.descendant(
        of: find.byType(OcptConflictInspectorGroup),
        matching: find.text(tr.conflictInspectorGroupContainedTitle(1)),
      ),
      findsOneWidget,
    );
  });
}
