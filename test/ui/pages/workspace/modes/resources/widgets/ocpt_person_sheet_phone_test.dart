// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_avatar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_image_rights_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_logistics_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_meals_health_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_field.dart';

import 'ocpt_person_sheet_test_doubles.dart';

/// Load the app's own fonts, the test font being far wider than the ones the app draws with.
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

/// Pump a minor's sheet, carrying a mileage rate and an image-rights date, [width] wide.
Future<void> _pumpSheet(WidgetTester tester, {required double width, double textScale = 1}) async {
  tester.view.physicalSize = Size(width, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final app = buildSheet(
    person: testPerson(
      firstName: "Marguerite",
      lastName: "Villeneuve",
      email: "marguerite.villeneuve@example.org",
      birthDate: DateTime(2015),
    ),
  ) as MaterialApp;
  // The doubles' own box pins the sheet to a width: its child is what is pumped here.
  final sheet = ((app.home! as Scaffold).body! as SizedBox).child!;

  await tester.pumpWidget(
    MaterialApp(
      theme: ocpt_theme.ocptTheme.lightThemeData,
      localizationsDelegates: app.localizationsDelegates,
      supportedLocales: Tr.delegate.supportedLocales,
      navigatorKey: navigatorKey,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(body: sheet),
    ),
  );
  await tester.pumpAndSettle();
}

/// Type into the field [finder] finds, turn the screen from [from] px wide to [to], and tell
/// that the field kept its focus and its state.
Future<void> _expectTypingSurvives(
  WidgetTester tester,
  Finder finder, {
  required double from,
  required double to,
}) async {
  tester.view.physicalSize = Size(from, 4000);
  await tester.pumpAndSettle();
  await tester.enterText(finder, "12");
  await tester.pump();
  final editableFinder = find.descendant(of: finder, matching: find.byType(EditableText));
  final state = tester.state(editableFinder);

  tester.view.physicalSize = Size(to, 4000);
  await tester.pumpAndSettle();

  // The very same field, still focused: what it holds that was not reported yet is still there.
  expect(tester.state(editableFinder), same(state));
  expect(tester.widget<EditableText>(editableFinder).focusNode.hasFocus, isTrue);
}

/// Run the tests of the person sheet on a phone.
void main() {
  setUpAll(() async {
    OcptGlobalManager.instance;
    await _loadFont();
  });

  setUp(() async {
    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    managers.registerSingleton<OcptRouterManager>(RecordingRouterManager());
  });

  for (final textScale in [1.0, 1.3]) {
    testWidgets("stacks photo and cards on a phone, at text scale $textScale", (tester) async {
      await _pumpSheet(tester, width: 390, textScale: textScale);

      final avatar = tester.getRect(find.byType(OcptPersonSheetAvatar));
      final firstField = tester.getRect(find.byType(OcptResourcesSheetField).first);
      expect(firstField.top, greaterThan(avatar.bottom));

      final meals = tester.getRect(find.byType(OcptPersonSheetMealsHealthCard));
      final logistics = tester.getRect(find.byType(OcptPersonSheetLogisticsCard));
      expect(logistics.top, greaterThan(meals.bottom));
      expect(logistics.left, meals.left);
      final rights = tester.getRect(find.byType(OcptPersonSheetImageRightsCard));
      expect(rights.top, greaterThan(logistics.bottom));

      final tr = Tr.of(tester.element(find.byType(OcptPersonSheetLogisticsCard)));
      expect(
        tester.getRect(find.text(tr.resourcesTransportAutonomyYes)).right,
        lessThanOrEqualTo(logistics.right - 8),
      );
    });
  }

  testWidgets("nothing overflows on a narrow phone with large text", (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale("fr")];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await _pumpSheet(tester, width: 320, textScale: 2);

    expect(tester.takeException(), isNull);
  });

  testWidgets("keeps photo and cards side by side on a wide window", (tester) async {
    await _pumpSheet(tester, width: 700);

    final avatar = tester.getRect(find.byType(OcptPersonSheetAvatar));
    expect(
      tester.getRect(find.byType(OcptResourcesSheetField).first).left,
      greaterThan(avatar.right),
    );
    expect(
      tester.getRect(find.byType(OcptPersonSheetLogisticsCard)).top,
      tester.getRect(find.byType(OcptPersonSheetMealsHealthCard)).top,
    );
  });

  for (final (from, to) in [(390.0, 780.0), (780.0, 390.0)]) {
    testWidgets("keeps what is being typed from $from px to $to px", (tester) async {
      await _pumpSheet(tester, width: from);
      final tr = Tr.of(tester.element(find.byType(OcptPersonSheetLogisticsCard)));
      final chip = find.widgetWithText(ActionChip, "+");
      await tester.tap(chip.first);
      await tester.pumpAndSettle();
      final skill = find.widgetWithText(TextField, tr.resourcesAddSkillHint);

      await _expectTypingSurvives(tester, skill, from: from, to: to);
      expect(tester.widget<TextField>(skill).controller!.text, "12");
      await _expectTypingSurvives(tester, find.byType(TextField).first, from: from, to: to);
    });
  }
}
