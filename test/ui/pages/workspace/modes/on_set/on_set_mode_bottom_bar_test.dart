// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';

import 'on_set_scenarios_test_doubles.dart';

/// The day the scenarios follow.
final _day = DateTime(2099, 3);

/// The locale the scenarios mount the mode in.
Locale _locale = const Locale('en');

/// A harness mounting the mode in the locale a scenario picked.
class _LocaleHarness extends OnSetScenarioHarness {
  /// Wrap [child] like the shared harness does, in the locale and the brightness of the scenario.
  @override
  Widget wrap(Widget child) => MaterialApp(
    navigatorKey: onSetScenarioNavigatorKey,
    theme: ocpt_theme.ocptTheme.lightThemeData,
    darkTheme: ocpt_theme.ocptTheme.darkThemeData,
    locale: _locale,
    localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
    supportedLocales: Tr.delegate.supportedLocales,
    home: BlocProvider<OcptWorkspaceBloc>(
      create: (context) => OcptWorkspaceBloc(),
      child: Scaffold(body: child),
    ),
  );
}

/// Run the tests of the bottom bar of the on-set mode, and of what must hold at the narrowest
/// width in every text size and language.
void main() {
  final harness = _LocaleHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day with a shot being shot, with a take, and mount the mode.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    OcptOnSetMetrics metrics = OcptOnSetMetrics.touch,
    OcptOnSetTextSize textSize = OcptOnSetTextSize.normal,
  }) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.seedTake(dayId, shotIds.first);
    await harness.propertiesManager.onSetTextSize.store(textSize);
    await harness.mount(
      tester,
      size: size,
      metrics: metrics,
      isMobile: metrics == OcptOnSetMetrics.touch,
    );
  }

  /// Find the four accesses of the bar, in the order they are drawn.
  Finder accesses() =>
      find.descendant(of: find.byType(OcptOnSetBottomBar), matching: find.byType(OcptOnSetControl));

  /// Get the rectangles of the controls of the bar, left to right.
  List<Rect> barRects(WidgetTester tester) =>
      [for (final element in accesses().evaluate()) tester.getRect(find.byWidget(element.widget))]
        ..sort((a, b) => a.left.compareTo(b.left));

  setUp(() => _locale = const Locale('en'));

  testWidgets("the four accesses have the same size, with the gesture between the pairs", (
    tester,
  ) async {
    await open(tester);

    final rects = barRects(tester);

    expect(rects, hasLength(5));
    final accessRects = [rects[0], rects[1], rects[3], rects[4]];
    expect({for (final rect in accessRects) rect.size}, hasLength(1));
    expect(rects[2].left, greaterThan(rects[1].right));
    expect(rects[3].left, greaterThan(rects[2].right));
    // Not tiny: at least the touch height, and at least 56 wide.
    expect(accessRects.first.height, OcptOnSetMetrics.touch.large);
    expect(accessRects.first.width, greaterThanOrEqualTo(OcptOnSetBottomBar.minAccessWidth));
  });

  testWidgets("a wide bar is grouped in the middle with wider accesses", (tester) async {
    await open(tester, size: const Size(820, 1180));

    final rects = barRects(tester);

    final accessRects = [rects[0], rects[1], rects[3], rects[4]];
    expect({for (final rect in accessRects) rect.size}, hasLength(1));
    // At least the wide width, and more when the longest word needs it (the test font is wide).
    expect(accessRects.first.width, greaterThanOrEqualTo(OcptOnSetBottomBar.wideAccessWidth));
    expect(accessRects.first.height, OcptOnSetMetrics.touch.large);
    // Centred as a group: as much room on both sides, and none of it at the edges.
    final left = rects.first.left;
    final right = 820 - rects.last.right;
    expect((left - right).abs(), lessThan(1));
    expect(left, greaterThan(60));
  });

  testWidgets("with the pointer metrics an access is at least 48 high", (tester) async {
    await open(tester, size: const Size(900, 800), metrics: OcptOnSetMetrics.pointer);

    final rects = barRects(tester);

    expect(rects.first.height, greaterThanOrEqualTo(48));
    expect({
      for (final rect in rects.where((rect) => rect.width != rects[2].width)) rect.size,
    }, hasLength(1));
  });

  testWidgets("an access takes the accent look while its sheet is open", (tester) async {
    await open(tester);
    final tr = harness.trOf(tester);
    final before = tester.widget<OcptOnSetControl>(
      find.ancestor(of: find.text(tr.onSetTakesAccess), matching: find.byType(OcptOnSetControl)),
    );
    expect(before.look, OcptOnSetControlLook.resting);

    await harness.tap(tester, find.text(tr.onSetTakesAccess));

    final opened = tester.widget<OcptOnSetControl>(
      find.ancestor(of: find.text(tr.onSetTakesAccess), matching: find.byType(OcptOnSetControl)),
    );
    expect(opened.look, OcptOnSetControlLook.on);
  });

  for (final locale in const [Locale('en'), Locale('fr')]) {
    for (final textSize in OcptOnSetTextSize.values) {
      testWidgets("nothing overflows at 360 px in ${locale.languageCode} with the "
          "${textSize.name} text, and the accesses stay equal", (tester) async {
        _locale = locale;
        await open(tester, size: const Size(360, 740), textSize: textSize);
        final tr = harness.trOf(tester);

        final rects = barRects(tester);
        expect(rects, hasLength(5));
        expect({
          for (final rect in [rects[0], rects[1], rects[3], rects[4]]) rect.size,
        }, hasLength(1));
        expect(rects.first.left, greaterThanOrEqualTo(0));
        expect(rects.last.right, lessThanOrEqualTo(360));
        expect(tester.takeException(), isNull);

        // The banner of a current shot, then every access, then a consulted shot.
        expect(find.byType(OcptOnSetShotBanner), findsOneWidget);
        for (final label in [
          tr.onSetTextAccess,
          tr.onSetContinuityAccess,
          tr.onSetTakesAccess,
          tr.onSetNextUpTitle,
        ]) {
          await harness.tap(tester, find.text(label).last);
          expect(tester.takeException(), isNull, reason: label);
          await harness.tap(tester, find.text(label).last);
        }
        await harness.tap(tester, find.text(tr.onSetNextUpTitle).last);
        await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(2));
        expect(find.text(tr.onSetConsulted), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
