// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_circled_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_round_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_status_bar.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The heights a control of the mode's centre may have with the touch metrics.
const _allowedHeights = <double>[48, 56, 64];

/// The heights a control of the mode's centre may have with the pointer metrics.
const _pointerHeights = <double>[28, 36, 48];

/// The height of the toolbar plus the status bar, as measured on the test theme.
const _toolbarHeight = 44.0;

/// Find every control of the centre a finger may land on.
Finder _targets() => find.descendant(
  of: find.byType(OcptOnSetView),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is FilledButton ||
        widget is OutlinedButton ||
        widget is TextButton ||
        widget is IconButton ||
        widget is OcptOnSetControl ||
        (widget is OcptOnSetRowFrame && widget.onPressed != null),
  ),
);

/// Tell whether [widget] is a button drawn as a circle on purpose: the ring around a take's mark.
bool _isCircleByDesign(Widget widget) =>
    widget is OutlinedButton && widget.style?.shape?.resolve(const {}) is CircleBorder;

/// Check that the round button of the timer, which is a circle as wide as its word needs, is at
/// least as high as a deciding control and as wide as it is high.
void _expectRoundButtonsAreCircles(WidgetTester tester, double minimum) {
  for (final element in find.byType(OcptOnSetRoundButton).evaluate()) {
    final size = tester.getSize(find.byWidget(element.widget));
    expect(size.height, greaterThanOrEqualTo(minimum));
    expect(size.width, size.height);
  }
}

/// Run the tests freezing the heights of the on-set mode on a 390 by 844 phone.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("the banner and the bar keep their heights and every target is 48, 56 or 64", (
    tester,
  ) async {
    final shotIds = await harness.seedShots(2);
    await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    // Designate the first shot so the banner, the body and the bar all show.
    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(1));
    // The sheet's rows and the bar are targets already.
    for (final element in _targets().evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      // The circled mark is a circle by design, which its own test checks.
      if (_isCircleByDesign(element.widget)) {
        continue;
      }
      final height = size.height;
      expect(_allowedHeights, contains(height), reason: "${element.widget.runtimeType}");
    }
    await harness.tap(tester, find.text(tr.onSetMakeCurrent));
    await harness.pumpUntil(tester, () => find.text(tr.onSetValidateShot).evaluate().isNotEmpty);
    // The first take is shown ready, with its round timer button.
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetRoundButton).evaluate().isNotEmpty);
    _expectRoundButtonsAreCircles(tester, OcptOnSetMetrics.touch.large);

    expect(tester.getSize(find.byType(OcptOnSetShotBanner)).height, OcptOnSetMetrics.touch.large);
    expect(tester.getSize(find.byType(OcptOnSetBottomBar)).height, 80);
    for (final element in _targets().evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      // The circled mark is a circle by design, which its own test checks.
      if (_isCircleByDesign(element.widget)) {
        continue;
      }
      final height = size.height;
      expect(_allowedHeights, contains(height), reason: "${element.widget.runtimeType}");
    }

    // Validated: the banner and the bar have not moved, only the body changed.
    final bannerTop = tester.getTopLeft(find.byType(OcptOnSetShotBanner)).dy;
    final barTop = tester.getTopLeft(find.byType(OcptOnSetBottomBar)).dy;
    await harness.tap(tester, find.text(tr.onSetValidateShot));
    await harness.pumpUntil(tester, () => find.text(tr.onSetStatusValidated).evaluate().isNotEmpty);
    expect(tester.getTopLeft(find.byType(OcptOnSetShotBanner)).dy, bannerTop);
    expect(tester.getTopLeft(find.byType(OcptOnSetBottomBar)).dy, barTop);
    for (final element in _targets().evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      // The circled mark is a circle by design, which its own test checks.
      if (_isCircleByDesign(element.widget)) {
        continue;
      }
      final height = size.height;
      expect(_allowedHeights, contains(height), reason: "${element.widget.runtimeType}");
    }
  });

  testWidgets(
    "the status bar is 23 px high on the test theme and the body absorbs the difference",
    (tester) async {
      final shotIds = await harness.seedShots(1);
      await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
      await harness.mount(tester);

      final statusBarHeight = tester.getSize(find.byType(OcptWorkspaceStatusBar)).height;
      final viewHeight = tester.getSize(find.byType(OcptOnSetView)).height;
      // The mode's view takes whatever the toolbar and the status bar leave of the 844 px.
      expect(viewHeight, 844 - _toolbarHeight - statusBarHeight);
      expect(statusBarHeight, 23);
    },
  );

  testWidgets("with the pointer metrics every target is 28, 36 or 48 high", (tester) async {
    final shotIds = await harness.seedShots(2);
    await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.mount(tester, metrics: OcptOnSetMetrics.pointer);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetNextUpTitle));
    await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(1));
    for (final element in _targets().evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      // The circled mark is a circle by design, which its own test checks.
      if (_isCircleByDesign(element.widget)) {
        continue;
      }
      final height = size.height;
      expect(_pointerHeights, contains(height), reason: "${element.widget.runtimeType}");
    }
    await harness.tap(tester, find.text(tr.onSetMakeCurrent));
    await harness.pumpUntil(tester, () => find.text(tr.onSetValidateShot).evaluate().isNotEmpty);
    await harness.pumpUntil(tester, () => find.byType(OcptOnSetRoundButton).evaluate().isNotEmpty);
    _expectRoundButtonsAreCircles(tester, OcptOnSetMetrics.pointer.large);

    expect(
      tester.getSize(find.byType(OcptOnSetShotBanner)).height,
      greaterThanOrEqualTo(OcptOnSetMetrics.pointer.large),
    );
    for (final element in _targets().evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      // The circled mark is a circle by design, which its own test checks.
      if (_isCircleByDesign(element.widget)) {
        continue;
      }
      final height = size.height;
      expect(_pointerHeights, contains(height), reason: "${element.widget.runtimeType}");
    }

    await harness.tap(tester, find.text(tr.onSetValidateShot));
    await harness.pumpUntil(tester, () => find.text(tr.onSetStatusValidated).evaluate().isNotEmpty);
    for (final element in _targets().evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      // The circled mark is a circle by design, which its own test checks.
      if (_isCircleByDesign(element.widget)) {
        continue;
      }
      final height = size.height;
      expect(_pointerHeights, contains(height), reason: "${element.widget.runtimeType}");
    }
  });

  for (final metrics in [OcptOnSetMetrics.touch, OcptOnSetMetrics.pointer]) {
    for (final textSize in OcptOnSetTextSize.values) {
      testWidgets(
        "nothing overflows with the ${metrics.large} px metrics and the ${textSize.name} text",
        (tester) async {
          final shotIds = await harness.seedShots(2);
          for (final shotId in shotIds) {
            await harness.projectsManager.shotListService
                .updateShot(
                  database: harness.database,
                  shotId: shotId,
                  shotSize: const Value("Medium close-up"),
                  framing: const Value("Over the shoulder"),
                )
                .okOrFail;
          }
          await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
          await harness.propertiesManager.onSetTextSize.store(textSize);
          await harness.mount(tester, metrics: metrics);
          final tr = harness.trOf(tester);

          // Every surface the mode shows: the day sheet, the next up sheet, then the banner of
          // a current shot and of a consulted one. A layout overflow fails the test on its own.
          await harness.tap(tester, find.textContaining("${tr.scheduleDayTagPrefix}1 · "));
          await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
          await harness.tap(tester, find.text(tr.onSetNextUpTitle));
          await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(1));
          await harness.tap(tester, find.text(tr.onSetMakeCurrent));
          await harness.pumpUntil(
            tester,
            () => find.text(tr.onSetValidateShot).evaluate().isNotEmpty,
          );
          final bannerHeight = tester.getSize(find.byType(OcptOnSetShotBanner)).height;
          await harness.tap(tester, find.text(tr.onSetValidateShot));
          await harness.pumpUntil(
            tester,
            () => find.text(tr.onSetStatusValidated).evaluate().isNotEmpty,
          );
          // The banner's height follows its text, never the shot's status.
          expect(tester.getSize(find.byType(OcptOnSetShotBanner)).height, bannerHeight);
          await harness.tap(tester, find.text(tr.onSetNextUpTitle));
          await harness.tap(tester, find.byType(OcptOnSetRowFrame).last);

          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  /// Seed a day with a shot being shot that already has three takes, a verdict and a circle.
  Future<void> seedShotWithTakes() async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final service = harness.projectsManager.onSetService;
    for (var index = 0; index < 3; index++) {
      final takeId = await harness.seedTake(dayId, shotIds.first);
      if (index == 1) {
        await service
            .setTakeVerdict(
              database: harness.database,
              takeId: takeId,
              verdict: OcptTakeVerdict.good,
            )
            .okOrFail;
        await service
            .setTakeCircled(database: harness.database, takeId: takeId, isCircled: true)
            .okOrFail;
      }
    }
  }

  for (final (metrics, heights) in [
    (OcptOnSetMetrics.touch, _allowedHeights),
    (OcptOnSetMetrics.pointer, _pointerHeights),
  ]) {
    testWidgets("the take body, the log and the legend keep every target on the allowed heights "
        "with the ${metrics.large} px metrics", (tester) async {
      await seedShotWithTakes();
      await harness.mount(tester, metrics: metrics);
      final tr = harness.trOf(tester);

      void expectAllowedHeights() {
        for (final element in _targets().evaluate()) {
          final size = tester.getSize(find.byWidget(element.widget));
          // A round button is as wide as it is tall and may grow with its word.
          final isRound =
              element.widget is OcptOnSetRoundButton ||
              find
                  .ancestor(
                    of: find.byWidget(element.widget),
                    matching: find.byType(OcptOnSetCircledButton),
                  )
                  .evaluate()
                  .isNotEmpty;
          if (isRound) {
            expect(size.width, size.height);
            continue;
          }
          // A row grows with the lines it holds, and never goes under the smallest target.
          final isRow =
              element.widget is OcptOnSetRowFrame ||
              find
                  .ancestor(
                    of: find.byWidget(element.widget),
                    matching: find.byType(OcptOnSetTakeRow),
                  )
                  .evaluate()
                  .isNotEmpty;
          if (isRow) {
            expect(size.height, greaterThanOrEqualTo(heights.first));
            continue;
          }
          expect(heights, contains(size.height), reason: "${element.widget.runtimeType}");
        }
      }

      // The body: the neighbour button, the menu, the round buttons, the verdict row.
      expect(find.byTooltip(tr.onSetTakeMenuTooltip), findsOneWidget);
      expectAllowedHeights();
      final bannerTop = tester.getTopLeft(find.byType(OcptOnSetShotBanner)).dy;
      final barTop = tester.getTopLeft(find.byType(OcptOnSetBottomBar)).dy;

      // The log of takes, then its legend.
      await harness.tap(tester, find.text(tr.onSetTakesAccess));
      expect(find.byType(OcptOnSetTakeRow), findsNWidgets(3));
      expectAllowedHeights();
      await harness.tap(tester, find.byTooltip(tr.onSetMarksLegend));
      expectAllowedHeights();
      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      // Whatever the sheets did, the banner and the bar are where they were.
      expect(tester.getTopLeft(find.byType(OcptOnSetShotBanner)).dy, bannerTop);
      expect(tester.getTopLeft(find.byType(OcptOnSetBottomBar)).dy, barTop);
      expect(
        tester.getSize(find.byType(OcptOnSetBottomBar)).height,
        metrics.large + 2 * metrics.gap,
      );
    });

    for (final textSize in OcptOnSetTextSize.values) {
      testWidgets("the take body, the log and the legend do not overflow with the "
          "${metrics.large} px metrics and the ${textSize.name} text", (tester) async {
        await seedShotWithTakes();
        await harness.propertiesManager.onSetTextSize.store(textSize);
        await harness.mount(tester, metrics: metrics);
        final tr = harness.trOf(tester);

        // The menu, its entries, then a past take, the log and the legend: a layout overflow fails
        // the test on its own.
        await harness.tap(tester, find.byTooltip(tr.onSetTakeMenuTooltip));
        await harness.tap(tester, find.text(tr.onSetMarksLegend));
        await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
        await harness.tap(tester, find.widgetWithText(OcptOnSetRoundButton, tr.onSetTimerStart));
        await harness.tap(tester, find.text(tr.onSetTakePreviousLabel(2)));
        await harness.tap(tester, find.text(tr.onSetTakesAccess));
        await harness.tap(tester, find.byTooltip(tr.onSetMarksLegend));

        expect(tester.takeException(), isNull);
      });
    }
  }

  test("the on-set theme carries the metrics it was given", () {
    final base = ThemeData(extensions: const [OcptOnSetMetrics.touch]);

    final pointerTheme = ocptOnSetThemeOf(base, OcptOnSetMetrics.pointer);

    expect(pointerTheme.extension<OcptOnSetMetrics>(), OcptOnSetMetrics.pointer);
    expect(pointerTheme.listTileTheme.minTileHeight, OcptOnSetMetrics.pointer.medium);
  });
}
