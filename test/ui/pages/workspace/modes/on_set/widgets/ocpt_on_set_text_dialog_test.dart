// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_dialog.dart';

/// Open the dialog on a 360 by 640 phone with a keyboard of [keyboard] pixels, text at
/// [textScale], and eight chips over the field.
Future<void> _open(WidgetTester tester, {required double textScale, double keyboard = 300}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      locale: const Locale('en', 'GB'),
      theme: ocptOnSetThemeOf(ThemeData(), OcptOnSetMetrics.touch.scaledBy(textScale)),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          viewInsets: EdgeInsets.only(bottom: keyboard),
        ),
        child: app!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => OcptOnSetTextDialog.show(
              context,
              title: 'Mounted lens',
              label: 'Lens',
              initialText: '',
              suggestions: const [
                '18 mm',
                '24 mm',
                '28 mm',
                '35 mm',
                '50 mm',
                '85 mm',
                '100 mm',
                '135 mm',
              ],
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Run the widget tests of the dialog asking for a text.
void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('keeps the field reachable under a keyboard at the text scale $scale', (
      tester,
    ) async {
      await _open(tester, textScale: scale);

      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), '50 mm');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
      final field = tester.getRect(find.byType(TextField));
      expect(field.bottom, lessThanOrEqualTo(640 - 300));
      expect(field.top, greaterThanOrEqualTo(0));
    });
  }
}
