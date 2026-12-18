// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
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
