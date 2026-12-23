// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the scenarios follow.
final _day = DateTime(2099, 3);

/// Run the tests of the three verdicts of a take laid out on the phone widths.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(() async {
    await harness.setUpAll();
    // The real face, so that the widths measured are the ones a screen shows.
    const fonts = 'assets/fonts/roboto';
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        Future.value(ByteData.sublistView(File('$fonts/Roboto-$weight.ttf').readAsBytesSync())),
      );
    }
    await loader.load();
  });
  setUp(harness.setUp);
  tearDown(() {
    harness.locale = null;

    return harness.tearDown();
  });

  /// Seed a day with a shot being shot and a take, and mount the mode on [size].
  Future<void> open(
    WidgetTester tester, {
    required Size size,
    required OcptOnSetTextSize textSize,
    required String languageCode,
    bool isMobile = true,
  }) async {
    harness.locale = Locale(languageCode);
    await harness.propertiesManager.onSetTextSize.store(textSize);
    await harness.propertiesManager.onSetRole.store(OcptOnSetRole.scriptSupervisor);
    final shotIds = await harness.seedShots(2);
    await harness.projectsManager.shotListService
        .updateShot(
          database: harness.database,
          shotId: shotIds.first,
          status: const Value(OcptShotStatus.toShoot),
        )
        .okOrFail;
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.seedTake(dayId, shotIds.first);
    await harness.mount(tester, size: size, isMobile: isMobile);
  }

  for (final languageCode in ['en', 'fr']) {
    for (final width in [360.0, 390.0]) {
      for (final textSize in OcptOnSetTextSize.values) {
        testWidgets(
          'lays the three verdicts out whole at $width, ${textSize.name}, $languageCode',
          (tester) async {
            await open(
              tester,
              size: Size(width, 740),
              textSize: textSize,
              languageCode: languageCode,
            );
            final tr = harness.trOf(tester);
            final words = [tr.onSetVerdictGood, tr.onSetVerdictPartial, tr.onSetVerdictNoGood];

            for (final word in words) {
              expect(find.text(word), findsOneWidget, reason: word);
              final paragraph = tester.renderObject<RenderParagraph>(find.text(word));
              // A word is never cut: the label breaks between its words only.
              expect(
                paragraph
                    .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: word.length))
                    .length,
                lessThanOrEqualTo(word.split(' ').length),
                reason: word,
              );
              final button = find.ancestor(
                of: find.text(word),
                matching: find.byType(OcptOnSetVerdictButton),
              );
              expect(tester.getRect(button).right, lessThanOrEqualTo(width), reason: word);
            }
            expect(tester.takeException(), isNull);

            if (textSize == OcptOnSetTextSize.normal) {
              // At the normal size the three verdicts share one line, on both phones.
              final tops = {
                for (final word in words)
                  tester
                      .getTopLeft(
                        find.ancestor(
                          of: find.text(word),
                          matching: find.byType(OcptOnSetVerdictButton),
                        ),
                      )
                      .dy,
              };
              expect(tops, hasLength(1));
            }
          },
        );
      }
    }
  }

  testWidgets('lights the partly verdict on a tap and clears it on the next', (tester) async {
    await open(
      tester,
      size: const Size(390, 844),
      textSize: OcptOnSetTextSize.normal,
      languageCode: 'en',
    );
    final tr = harness.trOf(tester);
    final partly = find.ancestor(
      of: find.text(tr.onSetVerdictPartial),
      matching: find.byType(OcptOnSetVerdictButton),
    );

    expect(tester.widget<OcptOnSetVerdictButton>(partly).isOn, isFalse);
    await harness.tap(tester, partly);
    expect(tester.widget<OcptOnSetVerdictButton>(partly).isOn, isTrue);
    await harness.tap(tester, partly);
    expect(tester.widget<OcptOnSetVerdictButton>(partly).isOn, isFalse);
  });

  for (final width in [236.0, 390.0]) {
    testWidgets('keeps the three opinions of a device whole in a column $width wide', (
      tester,
    ) async {
      await tester.pumpWidget(
        harness.wrap(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: OcptOnSetDeviceVerdictRow(
                kind: OcptRecordingDeviceKind.camera,
                label: 'A',
                opinion: OcptTakeVerdict.partial,
                onOpinionSelected: (_) {},
                noteButton: const SizedBox.square(dimension: 64),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tr = Tr.of(tester.element(find.byType(OcptOnSetDeviceVerdictRow)));

      for (final word in [tr.onSetVerdictGood, tr.onSetVerdictPartial, tr.onSetVerdictNoGood]) {
        expect(find.text(word), findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(find.text(word));
        expect(
          paragraph
              .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: word.length))
              .length,
          lessThanOrEqualTo(word.split(' ').length),
          reason: word,
        );
      }
      // The buttons take a line of their own under the name of the device where they would not fit.
      final buttons = find.byType(OcptOnSetVerdictButton);
      final tops = {for (var i = 0; i < 3; i++) tester.getTopLeft(buttons.at(i)).dy};
      expect(tops, hasLength(1));
      final square = tester.getRect(find.byType(OcptDeviceOpinionMark));
      expect(
        tops.single,
        width == 236 ? greaterThanOrEqualTo(square.bottom) : lessThan(square.bottom),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
