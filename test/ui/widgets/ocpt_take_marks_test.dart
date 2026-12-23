// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_square_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_circled_number.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// Mount [child] in the app theme and its localizations.
Widget _wrap(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme ?? ocpt_theme.ocptTheme.lightThemeData,
  localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
  supportedLocales: Tr.delegate.supportedLocales,
  home: Scaffold(body: Center(child: child)),
);

/// Run the tests of the three marks of a take, which no two are ever mistaken for each other.
void main() {
  testWidgets("a verdict is a rounded rectangle carrying its word, in its colour", (tester) async {
    await tester.pumpWidget(_wrap(const OcptVerdictMark(verdict: OcptTakeVerdict.good)));
    final tr = Tr.of(tester.element(find.byType(OcptVerdictMark)));
    final theme = Theme.of(tester.element(find.byType(OcptVerdictMark)));

    expect(find.text(tr.onSetVerdictGood), findsOneWidget);
    final decoration =
        tester.widget<DecoratedBox>(find.byType(DecoratedBox).first).decoration as BoxDecoration;
    expect(decoration.color, OcptVerdictMark.colorOf(theme, OcptTakeVerdict.good));
    expect(decoration.shape, BoxShape.rectangle);
    expect(decoration.borderRadius, isNotNull);
    expect(tester.getSize(find.byType(OcptVerdictMark)).height, OcptVerdictMark.minHeight);

    await tester.pumpWidget(_wrap(const OcptVerdictMark(verdict: OcptTakeVerdict.noGood)));
    expect(find.text(tr.onSetVerdictNoGood), findsOneWidget);
    expect(
      OcptVerdictMark.colorOf(theme, OcptTakeVerdict.noGood),
      const Color(ocptVerdictNoGoodFillColor),
    );
    expect(
      OcptVerdictMark.colorOf(theme, OcptTakeVerdict.noGood),
      isNot(OcptVerdictMark.colorOf(theme, OcptTakeVerdict.good)),
    );
  });

  testWidgets("a partly good verdict carries its word in an orange of its own", (tester) async {
    await tester.pumpWidget(_wrap(const OcptVerdictMark(verdict: OcptTakeVerdict.partial)));
    final tr = Tr.of(tester.element(find.byType(OcptVerdictMark)));
    final theme = Theme.of(tester.element(find.byType(OcptVerdictMark)));

    expect(find.text(tr.onSetVerdictPartial), findsOneWidget);
    final fill = OcptVerdictMark.colorOf(theme, OcptTakeVerdict.partial);
    expect(fill, const Color(ocptVerdictPartialFillColor));
    for (final other in [OcptTakeVerdict.good, OcptTakeVerdict.noGood]) {
      expect(fill, isNot(OcptVerdictMark.colorOf(theme, other)));
    }
    expect(fill, isNot(const Color(ocptCircledGoldColor)));
  });

  test("the verdict colours hold white text at 4.5:1, and the tint reads on a dark surface", () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();

      return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
    }

    const white = Color(ocptVerdictOnFillColor);
    for (final fill in [
      ocptVerdictGoodFillColor,
      ocptVerdictPartialFillColor,
      ocptVerdictNoGoodFillColor,
      ocptVerdictPartialDeepColor,
    ]) {
      expect(contrast(white, Color(fill)), greaterThanOrEqualTo(4.5), reason: '$fill');
    }
    for (final tint in [
      ocptVerdictGoodDarkTintColor,
      ocptVerdictPartialDarkTintColor,
      ocptVerdictNoGoodDarkTintColor,
    ]) {
      // On the near-black surface of the dark theme.
      expect(contrast(Color(tint), const Color(0xFF121212)), greaterThanOrEqualTo(4.5));
    }
    // The label of an unlit button reads over its own wash, on the surface of each theme.
    for (final theme in [
      ocpt_theme.ocptTheme.lightThemeData!,
      ocpt_theme.ocptTheme.darkThemeData!,
    ]) {
      for (final verdict in ocptTakeVerdictChoices) {
        final style = ocpt_theme.ocptOnSetVerdictButtonStyle(
          theme,
          OcptOnSetMetrics.touch,
          OcptOnSetTypography.touch,
          verdict,
          isLit: false,
        );
        final wash = Color.alphaBlend(
          style.backgroundColor!.resolve({})!,
          theme.scaffoldBackgroundColor,
        );
        expect(
          contrast(style.foregroundColor!.resolve({})!, wash),
          greaterThanOrEqualTo(4.5),
          reason: '$verdict ${theme.brightness}',
        );
      }
    }
    // The orange is told apart from the red and from the gold by its hue.
    final orange = HSLColor.fromColor(const Color(ocptVerdictPartialFillColor)).hue;
    final red = HSLColor.fromColor(const Color(ocptVerdictNoGoodFillColor)).hue;
    final gold = HSLColor.fromColor(const Color(ocptCircledGoldColor)).hue;
    expect((orange - red).abs(), greaterThan(15));
    expect((gold - orange).abs(), greaterThan(10));
  });

  testWidgets("a partly good square is split in two halves, the second much darker", (
    tester,
  ) async {
    for (final theme in [ocpt_theme.ocptTheme.lightThemeData, ocpt_theme.ocptTheme.darkThemeData]) {
      await tester.pumpWidget(
        _wrap(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              OcptDeviceOpinionMark(
                icon: Icons.videocam,
                opinion: OcptTakeVerdict.partial,
                label: 'A',
              ),
              OcptOnSetDeviceSquareMark(square: (label: 'B', opinion: OcptTakeVerdict.partial)),
              OcptOnSetDeviceSquareMark(square: (label: 'C', opinion: OcptTakeVerdict.good)),
            ],
          ),
          theme: theme,
        ),
      );

      for (final square in [find.byType(OcptDeviceOpinionMark), find.text('B')]) {
        final box = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: square.evaluate().first.widget is OcptDeviceOpinionMark
                    ? square
                    : find.ancestor(of: square, matching: find.byType(OcptOnSetDeviceSquareMark)),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        final gradient = (box.decoration as BoxDecoration).gradient! as LinearGradient;
        expect(gradient.colors.first, const Color(ocptVerdictPartialFillColor));
        expect(gradient.colors.last, const Color(ocptVerdictPartialDeepColor));
        expect(gradient.stops, [0, 0.5, 0.5, 1]);
      }
      final good = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.ancestor(
                of: find.text('C'),
                matching: find.byType(OcptOnSetDeviceSquareMark),
              ),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((good.decoration as BoxDecoration).gradient, isNull);
    }
  });

  testWidgets("no verdict draws nothing at all", (tester) async {
    await tester.pumpWidget(_wrap(const OcptVerdictMark(verdict: OcptTakeVerdict.undecided)));

    expect(tester.getSize(find.byType(OcptVerdictMark)), Size.zero);
    expect(OcptVerdictMark.colorOf(ThemeData(), OcptTakeVerdict.undecided), isNull);
  });

  testWidgets("a device opinion is a square carrying an icon, never a word", (tester) async {
    await tester.pumpWidget(
      _wrap(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OcptDeviceOpinionMark(icon: Icons.videocam, opinion: OcptTakeVerdict.good),
            OcptDeviceOpinionMark(icon: Icons.videocam, opinion: OcptTakeVerdict.noGood),
            OcptDeviceOpinionMark(icon: Icons.mic, opinion: OcptTakeVerdict.undecided),
          ],
        ),
      ),
    );

    for (final mark in tester.widgetList<OcptDeviceOpinionMark>(
      find.byType(OcptDeviceOpinionMark),
    )) {
      expect(tester.getSize(find.byWidget(mark)), const Size.square(26));
    }
    expect(find.byType(Text), findsNothing);
    expect(find.byIcon(Icons.videocam), findsNWidgets(2));
    expect(find.byIcon(Icons.mic), findsOneWidget);
    // A no good opinion is struck through, which a good one is not.
    expect(find.byType(Transform), findsAtLeastNWidgets(1));
  });

  testWidgets("a circled number is ringed in gold, an uncircled one keeps the room of the ring", (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OcptCircledNumber(number: 4, isCircled: true),
            OcptCircledNumber(number: 5, isCircled: false),
          ],
        ),
      ),
    );

    final rings = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: find.byType(OcptCircledNumber), matching: find.byType(DecoratedBox)),
        )
        .map((box) => ((box.decoration as ShapeDecoration).shape as CircleBorder).side)
        .toList();
    expect(rings.first.color, const Color(ocptCircledGoldColor));
    expect(rings.last.color, Colors.transparent);
    expect(rings.last.width, rings.first.width);
    expect(find.text("4"), findsOneWidget);
    expect(find.text("5"), findsOneWidget);
    expect(
      tester.getSize(find.byType(OcptCircledNumber).first),
      tester.getSize(find.byType(OcptCircledNumber).last),
    );
  });

  testWidgets("a circled number is as high as a row of the mode less the room of the ring", (
    tester,
  ) async {
    final base = ocpt_theme.ocptTheme.lightThemeData!;
    for (final metrics in [OcptOnSetMetrics.touch, OcptOnSetMetrics.pointer]) {
      await tester.pumpWidget(
        _wrap(
          const OcptCircledNumber(number: 12, isCircled: true),
          theme: ocpt_theme.ocptOnSetThemeOf(base, metrics),
        ),
      );
      // The theme change is animated, so let it settle.
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(OcptCircledNumber)).height,
        (metrics.medium - 8).clamp(24.0, 40.0),
      );
    }
  });
}
