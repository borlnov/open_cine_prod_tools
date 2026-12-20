// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_chip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_size_choice.dart';

import 'on_set_scenarios_test_doubles.dart';

/// The size of a small phone.
const _small = Size(360, 640);

/// The locales the words are checked in.
const _locales = [Locale('en', 'GB'), Locale('fr')];

/// Assert that no label of [choice] is cut in the middle of a word: it holds on as many lines as it
/// has words, at most.
void _expectNoWordCut(WidgetTester tester, Finder choice) {
  final labels = find.descendant(of: choice, matching: find.byType(Text));
  expect(labels, findsNWidgets(OcptOnSetTextSize.values.length));
  for (final element in labels.evaluate()) {
    final text = (element.widget as Text).data!;
    final paragraph = tester.renderObject<RenderParagraph>(find.byWidget(element.widget));
    final painter = TextPainter(
      text: paragraph.text,
      textDirection: paragraph.textDirection,
      textAlign: paragraph.textAlign,
      textScaler: paragraph.textScaler,
    )..layout(maxWidth: paragraph.size.width);
    final lines = painter.computeLineMetrics().length;
    painter.dispose();
    expect(
      lines,
      lessThanOrEqualTo(text.split(' ').length),
      reason: '"$text" is cut in $lines lines',
    );
    expect(paragraph.size.width, lessThanOrEqualTo(_small.width));
  }
  expect(tester.takeException(), isNull);
}

/// Run the tests of the choice of the text size, in the day sheet and in the help.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  group('in the drawing of the help', () {
    for (final locale in _locales) {
      for (final systemScale in [1.0, 2.0]) {
        testWidgets('at extra large on 360 wide, ${locale.languageCode}, system scale '
            '$systemScale: no word is cut', (tester) async {
          tester.view.physicalSize = _small;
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
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(systemScale)),
                child: child!,
              ),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: OcptOnSetHelpScope(
                    metrics: OcptOnSetMetrics.touch,
                    textSize: OcptOnSetTextSize.extraLarge,
                    child: OcptOnSetTextSizeChoice(
                      textSize: OcptOnSetTextSize.extraLarge,
                      onSelected: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          _expectNoWordCut(tester, find.byType(OcptOnSetTextSizeChoice));
        });
      }
    }

    testWidgets('the buttons share a line while every word fits, and stack when one does not', (
      tester,
    ) async {
      Future<double> heightAt(Size size, OcptOnSetTextSize textSize) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            theme: ocpt_theme.ocptTheme.darkThemeData,
            localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
            supportedLocales: Tr.delegate.supportedLocales,
            home: Scaffold(
              body: OcptOnSetHelpScope(
                metrics: OcptOnSetMetrics.touch,
                textSize: textSize,
                child: OcptOnSetTextSizeChoice(textSize: textSize, onSelected: (_) {}),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        return tester.getSize(find.byType(OcptOnSetTextSizeChoice)).height;
      }

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final roomy = await heightAt(const Size(900, 600), OcptOnSetTextSize.normal);
      final stacked = await heightAt(_small, OcptOnSetTextSize.extraLarge);

      expect(stacked, greaterThan(roomy * 2));
    });
  });

  group('in the day sheet of the mode', () {
    for (final locale in _locales) {
      testWidgets('at extra large on 360 wide, ${locale.languageCode}: no word is cut', (
        tester,
      ) async {
        harness.locale = locale;
        addTearDown(() => harness.locale = null);
        await harness.propertiesManager.onSetTextSize.store(OcptOnSetTextSize.extraLarge);
        final shotIds = await harness.seedShots(2);
        await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
        await harness.mount(tester, size: _small);

        await harness.tap(tester, find.byType(OcptOnSetDayChip));
        await tester.scrollUntilVisible(
          find.byType(OcptOnSetTextSizeChoice),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        _expectNoWordCut(tester, find.byType(OcptOnSetTextSizeChoice));
      });
    }
  });
}
