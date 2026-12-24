// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_element_sheet_return_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';

/// Run the tests of the layout of the return field of an element's sheet.
void main() {
  setUpAll(() async {
    // The real face, so that the widths measured are the ones a screen shows.
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(File('assets/fonts/roboto/Roboto-$weight.ttf').readAsBytesSync()),
        ),
      );
    }
    await loader.load();
  });

  /// Pump the field as the element sheet lays it out on a screen [width] wide: in the second of
  /// two cards side by side.
  Future<Tr> pumpField(WidgetTester tester, {required double width}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ocptTheme.lightThemeData,
        locale: const Locale('fr'),
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 26),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(child: SizedBox()),
                const SizedBox(width: 12),
                Expanded(
                  child: OcptResourcesSheetCard(
                    title: 'Suivi',
                    child: OcptElementSheetReturnField(
                      elementId: 'e1',
                      date: DateTime(2026, 9, 28),
                      minute: 18 * 60,
                      onChanged: (date, minute, {required bases}) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    return Tr.of(tester.element(find.byType(OcptElementSheetReturnField)));
  }

  /// Check that [value] is laid out whole inside its box.
  void expectUnclipped(WidgetTester tester, String value) {
    final paragraph = tester.renderObject<RenderParagraph>(find.text(value));

    expect(paragraph.didExceedMaxLines, isFalse, reason: value);
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
      reason: value,
    );
  }

  for (final width in [360.0, 1200.0]) {
    testWidgets("reads the day and the hour whole at ${width.toInt()} px", (tester) async {
      final tr = await pumpField(tester, width: width);

      expect(tester.takeException(), isNull);
      expectUnclipped(tester, "28 sept. 2026");
      expectUnclipped(tester, "18:00");
      final cross = find.byTooltip(tr.resourcesElementClearReturnAction);
      expect(cross.hitTestable(), findsOneWidget);
      expect(tester.getRect(cross).right, lessThanOrEqualTo(width));
      final day = tester.getCenter(find.text("28 sept. 2026"));
      final time = tester.getCenter(find.text("18:00"));
      if (width < 600) {
        expect(time.dy, greaterThan(day.dy));
      } else {
        expect(time.dy, day.dy);
      }
    });
  }
}
