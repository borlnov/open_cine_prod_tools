// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_elapsed.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_circled_number.dart';

import 'on_set_scenarios_test_doubles.dart';

/// Read the style of the one text found by [finder] below [of].
TextStyle? _styleOf(Finder of, Finder finder) =>
    _widgetOf<Text>(find.descendant(of: of, matching: finder).first).style;

/// Get the one widget [finder] finds.
T _widgetOf<T extends Widget>(Finder finder) => finder.evaluate().first.widget as T;

/// Run the tests freezing the type of the on-set mode: Roboto Mono for the codes and figures, and
/// the sizes of the touch typography.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  testWidgets("the codes and the figures are drawn in Roboto Mono at the touch sizes", (
    tester,
  ) async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.seedTake(dayId, shotIds.first);
    await harness.mount(tester);
    final tr = harness.trOf(tester);
    const typography = OcptOnSetTypography.touch;

    final banner = _styleOf(find.byType(OcptOnSetShotBanner), find.byType(Text));
    expect(banner?.fontFamily, ocptRobotoMonoFontFamily);
    expect(banner?.fontSize, typography.shotCode.fontSize);
    expect(banner?.fontWeight, FontWeight.w700);

    final title = _styleOf(find.byType(OcptOnSetBody), find.text(tr.onSetTakeTitle(1)));
    expect(title?.fontFamily, ocptRobotoMonoFontFamily);
    expect(title?.fontSize, typography.takeTitle.fontSize);

    final timer = _styleOf(find.byType(OcptOnSetTakeElapsed), find.byType(Text));
    expect(timer?.fontFamily, ocptRobotoMonoFontFamily);
    expect(timer?.fontSize, typography.timer.fontSize);
    expect(timer?.fontWeight, FontWeight.w500);

    await harness.tap(tester, find.text(tr.onSetTakesAccess));
    final number = _styleOf(find.byType(OcptCircledNumber), find.byType(Text));
    expect(number?.fontFamily, ocptRobotoMonoFontFamily);
    expect(number?.fontSize, typography.listCode.fontSize);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a large button gets the size of the large label", (tester) async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    final button = _widgetOf<OutlinedButton>(
      find.widgetWithText(OutlinedButton, tr.onSetValidateShot),
    );
    final style = button.style?.textStyle?.resolve({});

    expect(style?.fontSize, OcptOnSetTypography.touch.largeLabel.fontSize);
    expect(style?.fontFamily, ocptUiFontFamily);
    expect(style?.fontWeight, FontWeight.w600);
  });

  test("the on-set theme carries the typography matching its metrics", () {
    final base = ThemeData();

    final touch = ocptOnSetThemeOf(base, OcptOnSetMetrics.touch);
    final pointer = ocptOnSetThemeOf(base, OcptOnSetMetrics.pointer);

    expect(touch.extension<OcptOnSetTypography>(), OcptOnSetTypography.touch);
    expect(pointer.extension<OcptOnSetTypography>(), OcptOnSetTypography.pointer);
    expect(
      pointer.filledButtonTheme.style?.textStyle?.resolve({})?.fontSize,
      OcptOnSetTypography.pointer.mediumLabel.fontSize,
    );
    expect(touch.outlinedButtonTheme.style?.textStyle?.resolve({})?.fontFamily, ocptUiFontFamily);
  });
}
