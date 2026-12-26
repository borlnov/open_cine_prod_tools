// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_strip_agenda.dart';

/// Load the app's own font, the test font being far wider than the one the app draws with.
Future<void> _loadFont() async {
  final loader = FontLoader("Roboto");
  for (final weight in ["Regular", "Medium", "SemiBold", "Bold"]) {
    loader.addFont(
      Future.value(
        ByteData.sublistView(File("assets/fonts/roboto/Roboto-$weight.ttf").readAsBytesSync()),
      ),
    );
  }
  await loader.load();
}

/// Pump one day card on a screen [width] wide.
Future<void> _pumpAgenda(WidgetTester tester, {required double width, double textScale = 1}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: ocpt_theme.ocptTheme.lightThemeData,
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: OcptScheduleStripAgenda(
            days: [
              OcptShootingDay(
                id: "day-1",
                date: DateTime(2026, 8, 4),
                dayNumber: 12,
                status: OcptShootingDayStatus.planned,
                crewNote: "",
                weatherNote: "",
                notes: "",
              ),
            ],
            selectedDayId: null,
            firstLocationByDayId: const {},
            dayTintOf: (_) => Colors.blue,
            blocksByDayId: const {},
            shotOf: (_) => null,
            timelineOf: (_) => null,
            arrivalMinuteOf: (_) => 480,
            alertsOfDay: (_) => const [],
            onDayOpenRequested: (_) {},
            onBlockSelected: (_, __) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Run the tests of the day cards on a phone.
void main() {
  setUpAll(_loadFont);

  for (final textScale in [1.0, 1.3]) {
    testWidgets("keeps the status on one line on a phone, at scale $textScale", (tester) async {
      await _pumpAgenda(tester, width: 390, textScale: textScale);

      final status = tester.getSize(find.text("Planned"));
      final date = tester.getSize(find.textContaining("Aug"));
      expect(status.height, lessThan(date.height * 1.5));
      expect(
        tester.getTopLeft(find.text("Planned")).dy,
        greaterThan(tester.getBottomLeft(find.textContaining("Aug")).dy),
      );
    });
  }

  for (final width in [700.0, 1200.0]) {
    testWidgets("keeps three columns $width px wide", (tester) async {
      await _pumpAgenda(tester, width: width);

      expect(
        tester.getTopLeft(find.text("Planned")).dx,
        greaterThan(tester.getTopRight(find.textContaining("Aug")).dx),
      );
    });
  }
}
