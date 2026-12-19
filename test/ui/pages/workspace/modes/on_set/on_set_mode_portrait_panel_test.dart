// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_overlays.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_area.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the scenarios follow.
final _day = DateTime(2099, 3);

/// Run the tests of a panel opened beside the shot on a tablet held upright, and of the status the
/// banner shows.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day with a shot of [status] being shot, with a take, and mount the mode on [size].
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(720, 1000),
    OcptOnSetTextSize textSize = OcptOnSetTextSize.normal,
    OcptShotStatus status = OcptShotStatus.toShoot,
  }) async {
    await harness.propertiesManager.onSetTextSize.store(textSize);
    final shotIds = await harness.seedShots(2);
    await harness.projectsManager.shotListService
        .updateShot(database: harness.database, shotId: shotIds.first, status: Value(status))
        .okOrFail;
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.seedTake(dayId, shotIds.first);
    await harness.mount(tester, size: size);
  }

  for (final textSize in OcptOnSetTextSize.values) {
    testWidgets('the shot stays whole and usable beside a panel at 720, ${textSize.name} text', (
      tester,
    ) async {
      await open(tester, textSize: textSize);
      final tr = harness.trOf(tester);

      for (final access in [
        tr.onSetTextAccess,
        tr.onSetContinuityAccess,
        tr.onSetTakesAccess,
        tr.onSetNextUpTitle,
      ]) {
        await harness.tap(tester, find.text(access).last);
        final drawer = tester.getRect(find.byKey(const ValueKey('on-set-drawer-surface')));
        final banner = tester.getRect(find.byType(OcptOnSetShotBanner));

        // The banner keeps the whole width, the body at least 328 beside the drawer.
        expect(banner.width, 720, reason: access);
        expect(drawer.left, greaterThanOrEqualTo(OcptOnSetDrawer.minBodyWidth), reason: access);
        expect(drawer.width, lessThanOrEqualTo(720 * OcptOnSetDrawer.widthFactor + 0.5));
        final controls = find.descendant(
          of: find.byType(OcptOnSetShotArea),
          matching: find.byWidgetPredicate(
            (widget) => widget is FilledButton || widget is OutlinedButton,
          ),
        );
        for (final element in controls.evaluate()) {
          final rect = tester.getRect(find.byWidget(element.widget));
          if (rect.top >= banner.bottom) {
            expect(rect.right, lessThanOrEqualTo(drawer.left + 0.5), reason: access);
            expect(rect.left, greaterThanOrEqualTo(0), reason: access);
          }
        }
        final ex = tester.takeException();
        expect(ex, isNull, reason: "$access ${(ex as FlutterError?)?.toStringDeep()}");

        // Its access closes it, and so do the system back and the Escape key.
        await harness.tap(tester, find.text(access).last);
        expect(find.byKey(const ValueKey('on-set-drawer-surface')), findsNothing);
        await harness.tap(tester, find.text(access).last);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('on-set-drawer-surface')), findsNothing);
        await harness.tap(tester, find.text(access).last);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('on-set-drawer-surface')), findsNothing);
      }
    });
  }

  testWidgets('a shot that is not validated shows a small tag, never a button', (tester) async {
    await open(tester);
    final tr = harness.trOf(tester);
    final tag = find.ancestor(
      of: find.text(tr.onSetStatusInProgress),
      matching: find.byType(DecoratedBox),
    );

    expect(
      find.ancestor(
        of: find.text(tr.onSetStatusInProgress),
        matching: find.byType(PopupMenuButton<VoidCallback>),
      ),
      findsNothing,
    );
    expect(tester.getSize(tag.first).height, lessThanOrEqualTo(32));
  });

  testWidgets('a validated shot shows a bordered button offering its choices', (tester) async {
    await open(tester, status: OcptShotStatus.shot);
    final tr = harness.trOf(tester);
    final button = find.ancestor(
      of: find.text(tr.onSetStatusValidated),
      matching: find.byType(PopupMenuButton<VoidCallback>),
    );

    expect(button, findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    await harness.tap(tester, button);
    expect(find.text(tr.onSetUndoValidation), findsWidgets);
    expect(find.text(tr.onSetRedoShot), findsWidgets);
  });

  testWidgets('a shot to redo offers its validation, and a shot to shoot nothing', (tester) async {
    await open(tester, status: OcptShotStatus.retake);
    final tr = harness.trOf(tester);
    final button = find.ancestor(
      of: find.text(tr.onSetRedoShot),
      matching: find.byType(PopupMenuButton<VoidCallback>),
    );

    expect(button, findsOneWidget);
    await harness.tap(tester, button);
    expect(find.text(tr.onSetValidateShot), findsWidgets);
  });
}
