// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_round_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_circled_number.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The first of the days far in the future: the mode opens on it.
final _day = DateTime(2099, 3);

/// Find the title of the take [number] in the body, which the bar's gesture may spell the same.
Finder _title(Tr tr, int number) =>
    find.descendant(of: find.byType(OcptOnSetBody), matching: find.text(tr.onSetTakeTitle(number)));

/// Find the central gesture of the bar creating the take [number].
Finder _gesture(Tr tr, int number) => find.descendant(
  of: find.byType(OcptOnSetBottomBar),
  matching: find.text(tr.onSetAddTake(number)),
);

/// Run the scenarios of the takes in the on-set mode, which drive it from outside through a real
/// project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day holding [shotCount] shots, designate the first one and mount the mode, returning
  /// the ids of the day and of the shots.
  Future<({String dayId, List<String> shotIds})> openOnCurrentShot(
    WidgetTester tester, {
    int shotCount = 2,
    int takeCount = 0,
  }) async {
    final shotIds = await harness.seedShots(shotCount);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    for (var index = 0; index < takeCount; index++) {
      await harness.seedTake(dayId, shotIds.first);
    }
    await harness.mount(tester);

    return (dayId: dayId, shotIds: shotIds);
  }

  /// Tap [target] then let the real database answer until [isDone] holds.
  Future<void> tapUntil(WidgetTester tester, Finder target, bool Function() isDone) async {
    await tester.tap(target);
    await harness.pumpUntil(tester, isDone);
  }

  testWidgets("the plus take gesture creates the next take, number after number", (tester) async {
    final ids = await openOnCurrentShot(tester);
    final tr = harness.trOf(tester);

    // Nothing shot yet: the first take is shown ready, and the bar starts it.
    await harness.pumpUntil(tester, () => _title(tr, 1).evaluate().isNotEmpty);
    // The first take ready is not a saved take: there is nothing to circle yet.
    expect(find.text(tr.onSetNoCircledTake), findsNothing);
    expect(_gesture(tr, 1), findsNothing);
    expect(await harness.readTakes(), isEmpty);

    await tapUntil(
      tester,
      find.descendant(of: find.byType(OcptOnSetBottomBar), matching: find.text(tr.onSetTimerStart)),
      () => _gesture(tr, 2).evaluate().isNotEmpty,
    );
    expect(find.text(tr.onSetNoTake), findsNothing);
    expect(_gesture(tr, 2), findsOneWidget);
    // A take of a shot with takes, none circled, says so above the validation.
    expect(find.text(tr.onSetNoCircledTake), findsOneWidget);

    await tapUntil(tester, _gesture(tr, 2), () => _title(tr, 2).evaluate().isNotEmpty);

    final takes = await harness.readTakes();
    expect([for (final take in takes) take.takeNumber], [1, 2]);
    expect(takes.every((take) => take.shotId == ids.shotIds.first), isTrue);
    expect(takes.every((take) => take.verdict == OcptTakeVerdict.undecided), isTrue);
  });

  testWidgets("a take is judged, the verdict taken back and changed, then circled", (tester) async {
    await openOnCurrentShot(tester, takeCount: 1);
    final tr = harness.trOf(tester);
    final good = find.widgetWithText(OutlinedButton, tr.onSetVerdictGood);

    // Unlit, a verdict is already told by its 2 px border and its label.
    final unlit = tester.widget<OutlinedButton>(good).style!;
    expect(unlit.side!.resolve({})!.width, 2);
    expect(unlit.side!.resolve({})!.color.a, closeTo(0.75, 0.01));
    final isDark = Theme.of(tester.element(good)).brightness == Brightness.dark;
    expect(
      unlit.foregroundColor!.resolve({}),
      isDark
          ? const Color(ocptVerdictGoodDarkTintColor)
          : Color.lerp(const Color(ocptVerdictGoodFillColor), const Color(0xFF000000), 0.15),
    );

    await tapUntil(
      tester,
      good,
      () => find.widgetWithText(FilledButton, tr.onSetVerdictGood).evaluate().isNotEmpty,
    );
    expect((await harness.readTakes()).single.verdict, OcptTakeVerdict.good);
    final lit = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, tr.onSetVerdictGood))
        .style!;
    expect(lit.backgroundColor!.resolve({}), const Color(ocptVerdictGoodFillColor));
    expect(lit.foregroundColor!.resolve({}), const Color(ocptVerdictOnFillColor));

    // Pressing the lit verdict takes it back.
    await tapUntil(
      tester,
      find.widgetWithText(FilledButton, tr.onSetVerdictGood),
      () => find.widgetWithText(FilledButton, tr.onSetVerdictGood).evaluate().isEmpty,
    );
    expect((await harness.readTakes()).single.verdict, OcptTakeVerdict.undecided);

    await tapUntil(
      tester,
      find.widgetWithText(OutlinedButton, tr.onSetVerdictNoGood),
      () => find.widgetWithText(FilledButton, tr.onSetVerdictNoGood).evaluate().isNotEmpty,
    );
    expect((await harness.readTakes()).single.verdict, OcptTakeVerdict.noGood);

    // The verdict never moves the shot, and circling is a mark of its own.
    expect(find.text(tr.onSetNoCircledTake), findsOneWidget);
    await tapUntil(
      tester,
      find.widgetWithText(OutlinedButton, tr.onSetCircled),
      () => find.text(tr.onSetNoCircledTake).evaluate().isEmpty,
    );
    expect((await harness.readTakes()).single.isCircled, isTrue);
    expect((await harness.readTakes()).single.verdict, OcptTakeVerdict.noGood);
  });

  testWidgets("a long press on circled explains the marks", (tester) async {
    await openOnCurrentShot(tester, takeCount: 1);
    final tr = harness.trOf(tester);

    await tester.longPress(find.widgetWithText(OutlinedButton, tr.onSetCircled));
    await tester.pumpAndSettle();

    expect(find.text(tr.onSetLegendTitle), findsOneWidget);
    expect(find.text(tr.onSetLegendCircled), findsOneWidget);
    expect(find.text(tr.onSetLegendVerdict), findsOneWidget);
    expect(find.text(tr.onSetLegendDeviceOpinion), findsOneWidget);
    // Nothing was written by the press.
    expect((await harness.readTakes()).single.isCircled, isFalse);

    await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
    expect(find.text(tr.onSetLegendTitle), findsNothing);
  });

  testWidgets("the timer starts, stops and writes how long the take ran", (tester) async {
    await openOnCurrentShot(tester, takeCount: 1);
    final tr = harness.trOf(tester);
    expect(find.text("0:00"), findsOneWidget);

    await harness.tap(tester, find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStart));
    expect(find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStop), findsOneWidget);
    final stop = find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStop);
    final error = Theme.of(tester.element(find.byType(OcptOnSetBody))).colorScheme.error;
    // The stop is ringed in the error colour, over a wash of it.
    final ring =
        tester
                .widget<Material>(find.descendant(of: stop, matching: find.byType(Material)).first)
                .shape!
            as CircleBorder;
    expect(ring.side, BorderSide(color: error, width: 2));
    expect(tester.widget<OcptOnSetRoundButton>(stop).isRunning, isTrue);
    expect(harness.projectsManager.takeTimers.snapshot, hasLength(1));

    await tapUntil(
      tester,
      find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStop),
      () => find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStart).evaluate().isNotEmpty,
    );

    expect(harness.projectsManager.takeTimers.snapshot, isEmpty);
    expect((await harness.readTakes()).single.durationMs, isNotNull);
  });

  testWidgets("a stopped take keeps its measured time on screen, never going back to 0:00", (
    tester,
  ) async {
    await openOnCurrentShot(tester, takeCount: 1);
    final tr = harness.trOf(tester);
    final take = (await harness.readTakes()).single;
    harness.projectsManager.takeTimers.start(
      take.id,
      DateTime.now().subtract(const Duration(seconds: 42)),
    );
    await tester.pumpWidget(const SizedBox());
    await harness.mount(tester);
    final timeShown = find.textContaining(RegExp(r"^0:4[2-9]$"));
    expect(timeShown, findsOneWidget);

    // The write of the duration is held open: another transaction owns the database until it is
    // told to let go, so the screen is looked at between the press and the stored take.
    final release = Completer<void>();
    final held = Completer<void>();
    final holding = harness.database.transaction(() async {
      held.complete();
      await release.future;
    });
    await tester.runAsync(() => held.future);

    await tester.tap(find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStop));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    // The timer is stopped, the stored take has no duration yet, and the time is still there.
    expect(find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStart), findsOneWidget);
    expect(find.text("0:00"), findsNothing);
    expect(timeShown, findsOneWidget);

    release.complete();
    await tester.runAsync(() => holding);
    await harness.pumpUntil(
      tester,
      () => find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStart).evaluate().isNotEmpty,
    );
    expect((await harness.readTakes()).single.durationMs, isNotNull);
    expect(find.text("0:00"), findsNothing);
    expect(timeShown, findsOneWidget);
  });

  testWidgets("a take keeps being timed while the mode is left and comes back", (tester) async {
    await openOnCurrentShot(tester, takeCount: 1);
    final tr = harness.trOf(tester);
    final take = (await harness.readTakes()).single;
    harness.projectsManager.takeTimers.start(
      take.id,
      DateTime.now().subtract(const Duration(seconds: 42)),
    );

    // Leave the mode, then come back to it: a new mode bloc is built over the same project.
    await tester.pumpWidget(const SizedBox());
    await harness.mount(tester);

    expect(find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStop), findsOneWidget);
    expect(find.textContaining(RegExp(r"^0:4[2-9]$")), findsOneWidget);
    expect((await harness.readTakes()).single.durationMs, isNull);
  });

  testWidgets("a past take is looked at with the neighbour buttons, then the last one again", (
    tester,
  ) async {
    await openOnCurrentShot(tester, takeCount: 3);
    final tr = harness.trOf(tester);
    expect(_title(tr, 3), findsOneWidget);
    expect(find.text(tr.onSetTakeNextLabel(3)), findsNothing);

    await harness.tap(tester, find.text(tr.onSetTakePreviousLabel(2)));
    expect(_title(tr, 2), findsOneWidget);
    expect(find.text(tr.onSetTakePreviousLabel(1)), findsOneWidget);
    expect(find.text(tr.onSetTakeNextLabel(3)), findsOneWidget);
    // A past take is not timed from here.
    expect(find.text(tr.onSetTimerStart), findsNothing);

    await harness.tap(tester, find.text(tr.onSetTakeNextLabel(3)));
    expect(_title(tr, 3), findsOneWidget);
    expect(find.text(tr.onSetTimerStart), findsOneWidget);
  });

  testWidgets("the log lists the takes of the shot, the most recent first, and opens one", (
    tester,
  ) async {
    await openOnCurrentShot(tester, takeCount: 3);
    final tr = harness.trOf(tester);
    final take = (await harness.readTakes())[1];
    await harness.projectsManager.onSetService
        .setTakeCircled(database: harness.database, takeId: take.id, isCircled: true)
        .okOrFail;
    await harness.projectsManager.onSetService
        .setTakeVerdict(database: harness.database, takeId: take.id, verdict: OcptTakeVerdict.good)
        .okOrFail;
    await tester.pumpWidget(const SizedBox());
    await harness.mount(tester);

    await harness.tap(tester, find.text(tr.onSetTakesAccess));

    final numbers = tester
        .widgetList<OcptCircledNumber>(find.byType(OcptCircledNumber))
        .map((number) => number.number);
    expect(numbers, [3, 2, 1]);
    expect(
      tester.widgetList<OcptCircledNumber>(find.byType(OcptCircledNumber)).map((n) => n.isCircled),
      [false, true, false],
    );
    // The shot area stays under the sheet, with its own verdict button.
    expect(
      find.descendant(
        of: find.byType(OcptOnSetSheetFrame),
        matching: find.text(tr.onSetVerdictGood),
      ),
      findsOneWidget,
    );

    await harness.tap(tester, find.byType(OcptOnSetRowFrame).last);

    expect(_title(tr, 1), findsOneWidget);
    expect(find.text(tr.onSetTakesAccess), findsOneWidget);
  });

  testWidgets("the log opens the legend from its header", (tester) async {
    await openOnCurrentShot(tester, takeCount: 1);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetTakesAccess));
    await harness.tap(tester, find.byTooltip(tr.onSetMarksLegend));

    expect(find.text(tr.onSetLegendCircled), findsOneWidget);
  });

  testWidgets("a take is deleted only once confirmed, and its number goes to the next one", (
    tester,
  ) async {
    await openOnCurrentShot(tester, takeCount: 2);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.byTooltip(tr.onSetTakeMenuTooltip));
    await harness.tap(tester, find.text(tr.onSetDeleteTake));
    expect(find.text(tr.onSetDeleteTakeTitle(2)), findsOneWidget);

    // Cancelling changes nothing.
    await harness.tap(tester, find.text(tr.onSetCancelAction));
    expect(await harness.readTakes(), hasLength(2));

    await harness.tap(tester, find.byTooltip(tr.onSetTakeMenuTooltip));
    await harness.tap(tester, find.text(tr.onSetDeleteTake));
    await tapUntil(
      tester,
      find.text(tr.onSetDeleteTakeAction),
      () => _gesture(tr, 2).evaluate().isNotEmpty,
    );

    expect([for (final take in await harness.readTakes()) take.takeNumber], [1]);
    expect(_title(tr, 1), findsOneWidget);
    expect(_gesture(tr, 2), findsOneWidget);
  });

  testWidgets("the next take can skip ahead to a number, never back", (tester) async {
    await openOnCurrentShot(tester, takeCount: 1);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.byTooltip(tr.onSetTakeMenuTooltip));
    await harness.tap(tester, find.text(tr.onSetTakeSkipTo));
    await tester.enterText(find.byType(TextField), "1");
    await harness.tap(tester, find.text(tr.onSetTakeSkipAction));
    // A number that is not above the next one is refused, and the dialog stays.
    expect(find.text(tr.onSetTakeSkipInvalid(1)), findsOneWidget);

    await tester.enterText(find.byType(TextField), "12");
    await harness.tap(tester, find.text(tr.onSetTakeSkipAction));
    await harness.pumpUntil(tester, () => _gesture(tr, 12).evaluate().isNotEmpty);
    expect(_gesture(tr, 12), findsOneWidget);

    await tapUntil(tester, _gesture(tr, 12), () => _title(tr, 12).evaluate().isNotEmpty);

    expect([for (final take in await harness.readTakes()) take.takeNumber], [1, 12]);
    expect(_gesture(tr, 13), findsOneWidget);
  });

  testWidgets("validating a shot with no circled take says so, and asks nothing", (tester) async {
    final ids = await openOnCurrentShot(tester, takeCount: 2);
    final tr = harness.trOf(tester);
    expect(find.text(tr.onSetNoCircledTake), findsOneWidget);

    await harness.tap(tester, find.text(tr.onSetValidateShot));
    await harness.pumpUntil(tester, () => find.text(tr.onSetStatusValidated).evaluate().isNotEmpty);

    expect((await harness.readShot(ids.shotIds.first)).status.name, "shot");
    // The takes did not move when the shot was validated.
    expect(await harness.readTakes(), hasLength(2));
    expect(find.text(tr.onSetNoCircledTake), findsNothing);
  });

  testWidgets("a shot looked at shows its own takes and offers no new one", (tester) async {
    final ids = await openOnCurrentShot(tester, takeCount: 1);
    await harness.seedTake(ids.dayId, ids.shotIds.last);
    await harness.seedTake(ids.dayId, ids.shotIds.last);
    await tester.pumpWidget(const SizedBox());
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.byType(OcptOnSetRowFrame).last);

    // The shot looked at is not the one being shot: its takes show, the bar goes back to live.
    expect(find.text(tr.onSetBackToLive), findsOneWidget);
    expect(_gesture(tr, 2), findsNothing);
    expect(_title(tr, 2), findsOneWidget);
  });
}
