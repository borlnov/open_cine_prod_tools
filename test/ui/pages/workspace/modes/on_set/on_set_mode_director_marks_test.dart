// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_circled_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the scenarios follow.
final _day = DateTime(2099, 3);

/// Run the tests of the director's marks of a take laid out on the phone widths.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(() async {
    await harness.setUpAll();
    // The real faces, so that the widths measured are the ones a screen shows.
    for (final (family, folder, weights) in const [
      ('Roboto', 'roboto', ['Regular', 'Medium', 'SemiBold', 'Bold']),
      ('RobotoMono', 'roboto_mono', ['Regular', 'Medium', 'Bold']),
    ]) {
      final loader = FontLoader(family);
      for (final weight in weights) {
        final file = File('assets/fonts/$folder/$family-$weight.ttf');
        loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      }
      await loader.load();
    }
  });
  setUp(harness.setUp);
  tearDown(() {
    harness.locale = null;

    return harness.tearDown();
  });

  /// Mount the director's mode on a partly good take recorded by [cameras] cameras and the sound
  /// recorder a take comes with.
  Future<void> open(
    WidgetTester tester, {
    required double width,
    required OcptOnSetTextSize textSize,
    required String languageCode,
    required int cameras,
  }) async {
    harness.locale = Locale(languageCode);
    await harness.propertiesManager.onSetTextSize.store(textSize);
    await harness.propertiesManager.onSetRole.store(OcptOnSetRole.director);
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    final takeId = await harness.seedTake(dayId, shotIds.first);
    final media = harness.projectsManager.onSetMediaService;
    for (var camera = 1; camera < cameras; camera++) {
      await media
          .createCamera(database: harness.database, takeId: takeId, label: 'BCD'[camera - 1])
          .okOrFail;
    }
    await harness.projectsManager.onSetService
        .setTakeVerdict(
          database: harness.database,
          takeId: takeId,
          verdict: OcptTakeVerdict.partial,
        )
        .okOrFail;
    await harness.mount(tester, size: Size(width, 844));
  }

  for (final languageCode in ['en', 'fr']) {
    for (final width in [360.0, 390.0]) {
      for (final textSize in [OcptOnSetTextSize.normal, OcptOnSetTextSize.values.last]) {
        for (var cameras = 1; cameras <= 4; cameras++) {
          testWidgets(
            'keeps the marks and Circled on screen at $width, ${textSize.name}, $languageCode, '
            '$cameras cameras',
            (tester) async {
              await open(
                tester,
                width: width,
                textSize: textSize,
                languageCode: languageCode,
                cameras: cameras,
              );
              final circled = find.byType(OcptOnSetCircledButton);
              await tester.ensureVisible(circled);
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              final button = tester.getRect(circled);
              expect(button.left, greaterThanOrEqualTo(0));
              expect(button.right, lessThanOrEqualTo(width));

              final devices = find.byType(OcptDeviceOpinionMark);
              expect(devices, findsNWidgets(cameras + 1));
              for (var index = 0; index <= cameras; index++) {
                final mark = tester.getRect(devices.at(index));
                expect(mark.width, moreOrLessEquals(OcptOnSetDeviceVerdictRow.squareSize));
                expect(mark.height, moreOrLessEquals(OcptOnSetDeviceVerdictRow.squareSize));
                expect(mark.left, greaterThanOrEqualTo(0));
                expect(mark.right, lessThanOrEqualTo(button.left));
              }
              final verdict = tester.getRect(find.byType(OcptVerdictMark));
              expect(verdict.right, lessThanOrEqualTo(button.left));
              // The button stays level with the first line of marks.
              expect(button.top, lessThanOrEqualTo(verdict.top));
              expect(verdict.bottom, lessThanOrEqualTo(button.bottom));
            },
          );
        }
      }
    }
  }
}
