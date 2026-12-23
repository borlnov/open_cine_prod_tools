// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_covered_total.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_resources_coverage.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financing_coverage_band.dart';

/// A coverage with large amounts and a quote only partly priced, the longest text the band prints.
const _coverage = OcptBudgetResourcesCoverage(
  needs: OcptBudgetCoveredTotal(amountCents: 123456789012, coveredLineCount: 6, lineCount: 9),
  received: OcptBudgetCoveredTotal(amountCents: 45678901234, coveredLineCount: 1, lineCount: 1),
  promisedCents: 56789012345,
  missingCents: 21000000000,
);

/// Run the tests of the gauge of the resources: it stacks where its row does not fit.
void main() {
  /// Mount the band in a window [width] wide, at [textScale], in [locale].
  Future<void> mount(
    WidgetTester tester, {
    required double width,
    required Locale locale,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ocpt_theme.ocptTheme.lightThemeData,
        locale: locale,
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: OcptBudgetFinancingCoverageBand(
              coverage: _coverage,
              currencyCode: 'EUR',
              onExpensesRequested: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final width in const [360.0, 440.0]) {
    for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('holds at $width wide, $locale, text x$scale: nothing is cut, the button stays '
            'inside and under the figures', (tester) async {
          await mount(tester, width: width, locale: locale, textScale: scale);
          final tr = Tr.of(tester.element(find.byType(OcptBudgetFinancingCoverageBand)));
          final button = find.text(tr.budgetFinancingCoverageExpensesAction);
          final title = find.text(tr.budgetFinancingCoverageTitle.toUpperCase());

          expect(tester.takeException(), isNull);
          expect(tester.getTopRight(button).dx, lessThanOrEqualTo(width));
          expect(tester.getTopLeft(button).dy, greaterThan(tester.getBottomLeft(title).dy));
        });
      }
    }
  }

  testWidgets('stays one row where the room allows it', (tester) async {
    await mount(tester, width: 1400, locale: const Locale('en', 'GB'));
    final tr = Tr.of(tester.element(find.byType(OcptBudgetFinancingCoverageBand)));
    final button = find.text(tr.budgetFinancingCoverageExpensesAction);
    final title = find.text(tr.budgetFinancingCoverageTitle.toUpperCase());

    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(button).dx, greaterThan(tester.getTopRight(title).dx));
  });
}
