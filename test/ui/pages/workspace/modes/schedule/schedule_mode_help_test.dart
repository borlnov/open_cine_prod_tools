// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_day_part_slot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/schedule_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_alerts_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_convocations_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_days_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_people_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_times_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_inspector.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_left_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'schedule_mode_scenarios_test_doubles.dart';

/// A day far from any clock the test could run on.
final _day = DateTime(2099, 3);

/// A window below the compact breakpoint that is no phone.
const _compact = Size(700, 900);

/// A phone.
const _phone = Size(360, 640);

/// Run the tests of the help of the schedule mode: when it opens, and that what its pages say is
/// what the mounted mode does.
void main() {
  final harness = ScheduleScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Read the modes this device saw the help of, once the real event loop wrote them.
  Future<Set<OcptWorkspaceMode>> seen(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

    return await harness.propertiesManager.modeHelpSeenModes.loadOrNull() ?? const {};
  }

  /// Let the real event loop go on for a while, to prove that nothing opens.
  Future<void> waitForNothing(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  /// Press the toolbar button that shows or hides the left panel.
  Future<void> toggleLeftPanel(WidgetTester tester) =>
      harness.tap(tester, find.byTooltip(harness.trOf(tester).workspaceToggleLeftDockTooltip));

  /// Find the drag sources of the mode: every row a block can be dragged by.
  final draggables = find.byWidgetPredicate((widget) => widget is Draggable);

  /// Seed a day with a meal and a break on its slot, returning the day id.
  Future<String> seedDayWithTwoBlocks() async {
    final dayId = await harness.seedDay(_day);
    final slotId = await harness.firstSlotOf(dayId);
    for (final kind in [OcptShootingBlockKind.meal, OcptShootingBlockKind.pause]) {
      await harness.projectsManager.scheduleService
          .createBlock(database: harness.database, slotId: slotId, kind: kind)
          .valueOrFail;
    }

    return dayId;
  }

  group('the help opens by itself', () {
    testWidgets('once, the first time, even with no day yet, and not again', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      expect((await harness.readSchedule()).days, isEmpty);
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);
      final tr = harness.trOf(tester);

      expect(dialog, findsOneWidget);
      expect(find.text(tr.scheduleHelpDaysTitle), findsOneWidget);

      await harness.tap(tester, find.text(tr.modeHelpSkipAction));
      expect(dialog, findsNothing);
      expect(await seen(tester), {OcptWorkspaceMode.schedule});

      await harness.mount(tester);
      await waitForNothing(tester);
      expect(dialog, findsNothing);
    });

    testWidgets('not under a read-only preview, which leaves the mode unseen', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      expect((await harness.projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
      await harness.mount(tester);
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('not when the mode was reached to reveal an object, even once the workspace '
        'has cleared the request', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final dayId = await harness.seedDay(_day);
      final request = OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: 'shooting_days',
          rowId: dayId,
          conflictId: 'c1',
          mode: OcptWorkspaceMode.schedule,
          steps: [OcptPlaceStep(tableName: 'shooting_days', rowId: dayId)],
        ),
      );
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(harness.wrap(OcptScheduleMode(objectRevealRequest: request)));
      await tester.pumpWidget(harness.wrap(const OcptScheduleMode()));
      await harness.pumpUntil(tester, () => harness.isShown(find.text('D1')));
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('and the entry of the menu, the first one, opens it again', (tester) async {
      await harness.mount(tester);
      expect(dialog, findsNothing);

      await harness.tap(tester, find.byIcon(Icons.more_vert));
      final tr = harness.trOf(tester);
      final entries = tester.widgetList<PopupMenuItem<void>>(find.byType(PopupMenuItem<void>));
      expect((entries.first.child! as Text).data, tr.modeHelpMenuEntry);

      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      expect(dialog, findsOneWidget);
    });
  });

  group('page 1: a day and its slots', () {
    testWidgets('the new day button asks for a date, then makes a day with a first slot', (
      tester,
    ) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      final newDay = find.descendant(
        of: find.byType(OcptScheduleLeftDock),
        matching: find.widgetWithIcon(IconButton, Icons.add),
      );
      expect(newDay, findsOneWidget);
      expect(tester.widget<IconButton>(newDay).tooltip, tr.scheduleNewDayAction);

      await harness.tap(tester, newDay);
      await harness.tap(tester, find.text('OK'));

      final schedule = await harness.readSchedule();
      expect(schedule.days, hasLength(1));
      expect(schedule.slotsByDayId[schedule.days.single.id], hasLength(1));
    });

    testWidgets('the slot button of the day adds another slot', (tester) async {
      final dayId = await harness.seedDay(_day);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.scheduleAddSlotAction));

      expect((await harness.readSchedule()).slotsByDayId[dayId], hasLength(2));
    });

    for (final size in const [_compact, _phone]) {
      testWidgets('a compact window holds the days list in a panel closed at first, at '
          '${size.width}', (tester) async {
        await harness.mount(tester, size: size);
        final tr = harness.trOf(tester);
        expect(ocptIsCompactWidth(size.width), isTrue);
        expect(find.byTooltip(tr.scheduleNewDayAction), findsNothing);
        expect(find.byType(OcptScheduleLeftDock), findsNothing);

        await toggleLeftPanel(tester);

        expect(find.byTooltip(tr.scheduleNewDayAction), findsOneWidget);
      });

      testWidgets('and a block pressed a second time, once the right panel is closed, opens it '
          'again, at ${size.width}', (tester) async {
        final dayId = await harness.seedDay(_day);
        await harness.projectsManager.scheduleService
            .createBlock(
              database: harness.database,
              slotId: await harness.firstSlotOf(dayId),
              kind: OcptShootingBlockKind.meal,
            )
            .valueOrFail;
        await harness.mount(tester, size: Size(size.width, 1400));
        final tr = harness.trOf(tester);
        // The time of the row: on a phone the title has no room left.
        final block = harness.inTimetable('→');
        expect(find.byType(OcptScheduleInspector), findsNothing);

        await harness.tap(tester, block);
        expect(find.byType(OcptScheduleInspector), findsOneWidget);

        await harness.tap(tester, find.byTooltip(tr.workspaceToggleRightDockTooltip));
        expect(find.byType(OcptScheduleInspector), findsNothing);

        await harness.tap(tester, block);
        expect(find.byType(OcptScheduleInspector), findsOneWidget);
      });
    }
  });

  testWidgets('a labelled block still says its kind on a phone, where the row has no icon', (
    tester,
  ) async {
    final dayId = await harness.seedDay(_day);
    await harness.projectsManager.scheduleService
        .createBlock(
          database: harness.database,
          slotId: await harness.firstSlotOf(dayId),
          kind: OcptShootingBlockKind.meal,
          label: 'Chez Paul',
        )
        .valueOrFail;
    await harness.mount(tester, size: const Size(360, 1400));
    final tr = harness.trOf(tester);

    expect(harness.inTimetable('Chez Paul'), findsOneWidget);
    expect(harness.inTimetable(tr.scheduleBlockKindMeal), findsOneWidget);
  });

  group('page 2: placing shots', () {
    testWidgets('the block menu offers the shot, which a window then places in the slot', (
      tester,
    ) async {
      final shotIds = await harness.seedShots(1);
      final dayId = await harness.seedDay(_day);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.scheduleAddBlockAction));
      await harness.tap(
        tester,
        find.widgetWithText(PopupMenuItem<OcptShootingBlockKind>, tr.scheduleBlockKindShot),
      );
      expect(find.text(tr.scheduleShotPickerDialogTitle), findsOneWidget);
      await harness.tap(
        tester,
        find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('1/1')),
      );

      expect((await harness.readSchedule()).blocksByDayId[dayId]!.single.shotId, shotIds.single);
    });

    testWidgets('the shots to place are listed but not dragged', (tester) async {
      await harness.seedShots(1);
      await harness.seedDay(_day);
      await harness.mount(tester);

      expect(harness.inLeftDock('1/1'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(OcptScheduleLeftDock), matching: draggables),
        findsNothing,
      );
    });

    testWidgets('the handle of a row reorders it within the slot', (tester) async {
      final dayId = await seedDayWithTwoBlocks();
      await harness.mount(tester);

      await tester.drag(find.byIcon(Icons.drag_indicator).first, const Offset(0, 120));
      await tester.pumpAndSettle();

      expect((await harness.readSchedule()).blocksByDayId[dayId]!.map((block) => block.kind), [
        OcptShootingBlockKind.pause,
        OcptShootingBlockKind.meal,
      ]);
    });

    testWidgets('the rest of the row moves the block to another slot of the day', (tester) async {
      final dayId = await harness.seedDay(_day);
      final first = await harness.firstSlotOf(dayId);
      final service = harness.projectsManager.scheduleService;
      final second = await service
          .createSlot(database: harness.database, shootingDayId: dayId, anchorMinute: 600)
          .valueOrFail;
      await service
          .createBlock(database: harness.database, slotId: first, kind: OcptShootingBlockKind.meal)
          .valueOrFail;
      await harness.mount(tester, size: const Size(1600, 1600));
      final tr = harness.trOf(tester);

      final start = tester.getCenter(harness.inTimetable(tr.scheduleBlockKindMeal));
      final target = tester.getCenter(find.text(tr.scheduleTimetableEmptyHint));
      final gesture = await tester.startGesture(start);
      for (var step = 1; step <= 10; step++) {
        await gesture.moveTo(Offset.lerp(start, target, step / 10)!);
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      final blocks = (await harness.readSchedule()).blocksByDayId[dayId]!;
      expect(blocks.single.slotId, second);
    });

    testWidgets('a day with a single slot has nowhere to drag a block to', (tester) async {
      await seedDayWithTwoBlocks();
      await harness.mount(tester);

      expect(find.byIcon(Icons.drag_indicator), findsNWidgets(2));
      expect(draggables, findsNothing);
    });
  });

  group('page 3: computed times', () {
    testWidgets('the menu of the time fixes one edge of the slot, then the other, which '
        'follows the durations', (tester) async {
      final dayId = await harness.seedDay(_day);
      final slotId = await harness.firstSlotOf(dayId);
      await harness.projectsManager.scheduleService
          .createBlock(
            database: harness.database,
            slotId: slotId,
            kind: OcptShootingBlockKind.meal,
            durationMinutes: 60,
          )
          .valueOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      final start = (await harness.readSchedule()).slotsByDayId[dayId]!.single.anchorMinute;
      expect(start, isNotNull);

      await harness.tap(tester, find.byTooltip(tr.scheduleSlotAnchorTooltip));
      await harness.tap(tester, find.text(tr.scheduleSlotAnchorEndFixed));
      var slot = (await harness.readSchedule()).slotsByDayId[dayId]!.single;
      expect(slot.anchorEdge, OcptShootingSlotAnchorEdge.end);
      // The edge now fixed is the one the durations led to.
      expect(slot.anchorMinute, start! + 60);

      await harness.tap(tester, find.byTooltip(tr.scheduleSlotAnchorTooltip));
      await harness.tap(tester, find.text(tr.scheduleSlotAnchorStartFixed));
      slot = (await harness.readSchedule()).slotsByDayId[dayId]!.single;
      expect(slot.anchorEdge, OcptShootingSlotAnchorEdge.start);
      expect(slot.anchorMinute, start);
    });

    testWidgets('the buttons by the duration change it by exactly five minutes', (tester) async {
      final dayId = await harness.seedDay(_day);
      await harness.projectsManager.scheduleService
          .createBlock(
            database: harness.database,
            slotId: await harness.firstSlotOf(dayId),
            kind: OcptShootingBlockKind.meal,
            durationMinutes: 60,
          )
          .valueOrFail;
      await harness.mount(tester);

      await harness.tap(
        tester,
        find.byWidgetPredicate(
          (widget) => widget is Icon && widget.icon == Icons.add && widget.size == 13,
        ),
      );
      expect((await harness.readSchedule()).blocksByDayId[dayId]!.single.durationMinutes, 65);

      await harness.tap(
        tester,
        find.byWidgetPredicate(
          (widget) => widget is Icon && widget.icon == Icons.remove && widget.size == 13,
        ),
      );
      expect((await harness.readSchedule()).blocksByDayId[dayId]!.single.durationMinutes, 60);
    });

    testWidgets('the pin of a block fixes it at its current time, the start the slot gives it', (
      tester,
    ) async {
      final dayId = await harness.seedDay(_day);
      await harness.projectsManager.scheduleService
          .createBlock(
            database: harness.database,
            slotId: await harness.firstSlotOf(dayId),
            kind: OcptShootingBlockKind.meal,
          )
          .valueOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      final schedule = await harness.readSchedule();
      expect(schedule.blocksByDayId[dayId]!.single.anchorMinute, isNull);
      final start = schedule.slotsByDayId[dayId]!.single.anchorMinute;

      await harness.tap(tester, find.byTooltip(tr.scheduleAnchorPinTooltip));

      expect((await harness.readSchedule()).blocksByDayId[dayId]!.single.anchorMinute, start);
    });
  });

  group('page 4: convocations and alerts', () {
    testWidgets('a person convoked on a slot shows in the convocations of the right panel', (
      tester,
    ) async {
      await harness.seedDay(_day);
      await harness.seedPerson('Alice');
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(find.text(tr.scheduleSlotPeopleSectionTitle.toUpperCase()), findsOneWidget);
      await harness.tap(tester, find.text(tr.scheduleAddCrewMemberAction));
      await harness.tap(tester, find.widgetWithText(PopupMenuItem<String>, 'Alice'));
      await harness.openDockTab(tester, tr.scheduleRightDockConvocationsTabLabel);

      final panel = find.byType(OcptScheduleConvocationsPanel);
      expect(find.descendant(of: panel, matching: find.textContaining('Alice')), findsWidgets);
      // The hour of arrival the mode works out for them.
      expect(
        find.descendant(of: panel, matching: find.textContaining(RegExp(r'\d{1,2}[:h]\d{2}'))),
        findsWidgets,
      );
    });

    testWidgets('a person convoked on two slots at the same time raises an alert', (tester) async {
      final dayId = await harness.seedDay(_day);
      final personId = await harness.seedPerson('Alice');
      final service = harness.projectsManager.scheduleService;
      final first = await harness.firstSlotOf(dayId);
      final startMinute = (await harness.readSchedule()).slotsByDayId[dayId]!.single.anchorMinute!;
      final second = await service
          .createSlot(database: harness.database, shootingDayId: dayId, anchorMinute: startMinute)
          .valueOrFail;
      for (final slotId in [first, second]) {
        await service
            .createBlock(
              database: harness.database,
              slotId: slotId,
              kind: OcptShootingBlockKind.meal,
              durationMinutes: 60,
            )
            .valueOrFail;
        await service
            .addSlotCrewMember(database: harness.database, slotId: slotId, personId: personId)
            .valueOrFail;
      }
      await harness.mount(tester, size: const Size(1600, 1400));
      final tr = harness.trOf(tester);

      await harness.openDockTab(tester, tr.scheduleRightDockAlertsTabLabel);

      expect(
        find.descendant(
          of: find.byType(OcptScheduleAlertsPanel),
          matching: find.text(tr.scheduleAlertKindPersonDoubleBooked),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a person convoked on a day they cannot work raises an alert', (tester) async {
      final dayId = await harness.seedDay(_day);
      final personId = await harness.seedPerson('Alice');
      await harness.projectsManager.peopleService
          .addUnavailability(
            database: harness.database,
            personId: personId,
            startDate: _day,
            endDate: _day,
            slot: OcptDayPartSlot.fullDay,
            reason: '',
          )
          .valueOrFail;
      await harness.projectsManager.scheduleService
          .addSlotCrewMember(
            database: harness.database,
            slotId: await harness.firstSlotOf(dayId),
            personId: personId,
          )
          .valueOrFail;
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.openDockTab(tester, tr.scheduleRightDockAlertsTabLabel);

      expect(
        find.descendant(
          of: find.byType(OcptScheduleAlertsPanel),
          matching: find.text(tr.scheduleAlertKindPersonUnavailable),
        ),
        findsOneWidget,
      );
    });
  });

  group('the drawings', () {
    /// Mount [drawing] in a window the width of a PC, in [locale].
    Future<void> pumpDrawing(WidgetTester tester, Widget drawing, Locale locale) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ocpt_theme.ocptTheme.darkThemeData,
          locale: locale,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: drawing)),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
      testWidgets('the days drawing shows the days list and a slot button, in $locale', (
        tester,
      ) async {
        await pumpDrawing(tester, const OcptScheduleHelpDaysDrawing(), locale);

        expect(find.byType(OcptScheduleLeftDock), findsOneWidget);
        expect(find.byIcon(Icons.add), findsWidgets);
      });

      testWidgets('the times drawing pins the block at the minute it starts, in $locale', (
        tester,
      ) async {
        await pumpDrawing(tester, const OcptScheduleHelpTimesDrawing(), locale);

        // The pinned block starts at half past nine, which its pin says and its time says.
        expect(find.textContaining('09:30 →'), findsOneWidget);
        expect(find.widgetWithText(TextField, '09:30'), findsOneWidget);
      });

      testWidgets('the people drawing names the slot the person is convoked on, in $locale', (
        tester,
      ) async {
        await pumpDrawing(tester, const OcptScheduleHelpPeopleDrawing(), locale);
        final tr = Tr.of(tester.element(find.byType(OcptScheduleHelpPeopleDrawing)));

        expect(find.textContaining(tr.scheduleHelpSampleSlot), findsWidgets);
        expect(find.textContaining(tr.scheduleHelpSamplePerson), findsWidgets);
      });
    }
  });

  group('the room', () {
    const sizes = <String, Size>{
      'a 360 x 640 phone': Size(360, 640),
      'a compact window': Size(700, 900),
      'a tablet': Size(900, 700),
      'a PC': Size(1400, 900),
    };

    for (final entry in sizes.entries) {
      for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
        testWidgets('${entry.key}, at the largest text size, holds the pages in $locale', (
          tester,
        ) async {
          tester.view.physicalSize = entry.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: ocpt_theme.ocptTheme.darkThemeData,
              locale: locale,
              localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
              supportedLocales: Tr.delegate.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => OcptModeHelpDialog.show(
                    context,
                    pagesBuilder: ocptScheduleHelpPagesOf,
                    isAutomatic: true,
                    onAutomaticChanged: (_) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          final tr = Tr.of(tester.element(find.byType(OcptModeHelpDialog)));

          for (var page = 0; page < 4; page++) {
            final button = find.text(page < 3 ? tr.modeHelpNextAction : tr.modeHelpDoneAction);
            expect(button, findsOneWidget);
            expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(entry.value.height));
            if (page < 3) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }

    testWidgets('the window narrowing to a phone with the help open keeps it whole', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ocpt_theme.ocptTheme.darkThemeData,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => OcptModeHelpDialog.show(
                context,
                pagesBuilder: ocptScheduleHelpPagesOf,
                isAutomatic: true,
                onAutomaticChanged: (_) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final tr = Tr.of(tester.element(find.byType(OcptModeHelpDialog)));
      await tester.tap(find.text(tr.modeHelpNextAction));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(find.text(tr.modeHelpNextAction), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text(tr.modeHelpNextAction)).dy,
        lessThanOrEqualTo(tester.view.physicalSize.height),
      );
    });
  });
}
