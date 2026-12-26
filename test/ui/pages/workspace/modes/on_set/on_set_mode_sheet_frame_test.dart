// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_drag_zone.dart';

import 'on_set_scenarios_test_doubles.dart';

/// The day the scenarios follow.
final _day = DateTime(2099, 3);

/// Run the tests of the bottom sheet the on-set mode opens over the shot area on a phone: the frame
/// it is drawn in, the ways it is closed, and what stays in view and usable around it.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day with a shot being shot and mount the mode on a phone.
  Future<void> open(WidgetTester tester) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.seedTake(dayId, shotIds.first);
    await harness.mount(tester);
  }

  /// Find the surface of the sheet.
  Finder surface() => find.byKey(const ValueKey('on-set-sheet-surface'));

  testWidgets("a sheet is drawn over the shot area, which stays, with the banner in view", (
    tester,
  ) async {
    await open(tester);
    final tr = harness.trOf(tester);
    final areaBefore = tester.getRect(find.byType(OcptOnSetShotBanner));

    await harness.tap(tester, find.text(tr.onSetTakesAccess));

    // The area is still under the scrim: the banner has not moved nor been replaced.
    expect(find.byType(OcptOnSetShotBanner), findsOneWidget);
    expect(tester.getRect(find.byType(OcptOnSetShotBanner)), areaBefore);
    // The sheet stops just under the banner, with rounded top corners.
    expect(tester.getTopLeft(surface()).dy, greaterThanOrEqualTo(areaBefore.bottom));
    expect(tester.getTopLeft(surface()).dy, lessThan(areaBefore.bottom + 1));
    final material = tester.widget<Material>(surface());
    final shape = material.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, const BorderRadius.vertical(top: Radius.circular(16)));
    // The scrim covers the banner too.
    expect(
      tester.getRect(find.byKey(const ValueKey('on-set-sheet-scrim'))).top,
      lessThanOrEqualTo(areaBefore.top),
    );
  });

  testWidgets("the text sheet keeps its short height with the take visible above it", (
    tester,
  ) async {
    await open(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetTextAccess));

    final top = tester.getTopLeft(surface()).dy;
    final bottom = tester.getBottomLeft(surface()).dy;
    expect(bottom - top, lessThan(500));
    expect(top, greaterThan(tester.getRect(find.byType(OcptOnSetShotBanner)).bottom + 100));
  });

  testWidgets("the bar stays visible and usable while a sheet is open", (tester) async {
    await open(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTakesAccess));
    final barBottom = tester.getBottomLeft(find.byType(OcptOnSetBottomBar)).dy;

    // The sheet ends where the bar starts: nothing of the bar is covered.
    expect(
      tester.getBottomLeft(surface()).dy,
      tester.getTopLeft(find.byType(OcptOnSetBottomBar)).dy,
    );
    await harness.tap(tester, find.text(tr.onSetNextUpTitle).last);
    expect(find.text(tr.onSetNewShotOpen), findsOneWidget);
    expect(tester.getBottomLeft(find.byType(OcptOnSetBottomBar)).dy, barBottom);

    // Tapping the access of the open sheet closes it.
    await harness.tap(tester, find.text(tr.onSetNextUpTitle).last);
    expect(surface(), findsNothing);
  });

  testWidgets("a sheet opened from another keeps its frame and does not slide again", (
    tester,
  ) async {
    await open(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTakesAccess));
    final frame = tester.element(find.byType(OcptOnSetSheetFrame));

    await tester.tap(find.text(tr.onSetNextUpTitle).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // The same frame, already at rest at the top it had.
    expect(tester.element(find.byType(OcptOnSetSheetFrame)), same(frame));
    expect(surface(), findsOneWidget);
    await tester.pumpAndSettle();
  });

  group("a sheet closes by", () {
    testWidgets("its cross", (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess));

      await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));

      expect(surface(), findsNothing);
    });

    testWidgets("a tap on the scrim", (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess));

      final scrim = tester.getRect(find.byKey(const ValueKey('on-set-sheet-scrim')));
      await tester.tapAt(scrim.topCenter + const Offset(0, 8));
      await tester.pumpAndSettle();

      expect(surface(), findsNothing);
    });

    testWidgets("a drag down from its header", (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess));

      await tester.drag(find.byType(OcptOnSetSheetHeader), const Offset(0, 160));
      await tester.pumpAndSettle();

      expect(surface(), findsNothing);
    });

    testWidgets("a drag down from its handle", (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetNextUpTitle));

      await tester.drag(find.byType(OcptSheetDragZone).first, const Offset(0, 160));
      await tester.pumpAndSettle();

      expect(surface(), findsNothing);
    });

    testWidgets("the system back", (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTakesAccess));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(surface(), findsNothing);
      expect(harness.routerManager.popCount, 0);
    });

    testWidgets("a drag down on the short text sheet, which can also be dragged up", (
      tester,
    ) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, find.text(tr.onSetTextAccess));
      final shortTop = tester.getTopLeft(surface()).dy;

      await tester.drag(find.byIcon(Icons.close), const Offset(0, -200));
      await tester.pumpAndSettle();
      final grownTop = tester.getTopLeft(surface()).dy;
      expect(grownTop, lessThan(shortTop));

      // Dragged part of the way back, it stays open and shorter.
      await tester.drag(find.byIcon(Icons.close), const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(surface()).dy, greaterThan(grownTop));
      expect(surface(), findsOneWidget);

      // Dragged down from its short height, it is put away.
      await tester.drag(find.byIcon(Icons.close), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(surface(), findsNothing);
    });
  });

  testWidgets("scrolling a list inside the sheet does not close it", (tester) async {
    await open(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTakesAccess));

    await tester.fling(find.byType(ListView).last, const Offset(0, 400), 2000);
    await tester.pumpAndSettle();

    expect(surface(), findsOneWidget);
  });

  testWidgets("a label being typed in a sheet is kept whichever way the sheet closes", (
    tester,
  ) async {
    await open(tester);
    final tr = harness.trOf(tester);
    final closers = <String, Future<void> Function()>{
      "the cross": () => harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip).last),
      "the scrim": () async {
        final scrim = tester.getRect(find.byKey(const ValueKey('on-set-sheet-scrim')));
        await tester.tapAt(scrim.topCenter + const Offset(0, 8));
        await tester.pumpAndSettle();
      },
      "a drag down": () async {
        await tester.drag(find.byType(OcptOnSetSheetHeader), const Offset(0, 160));
        await tester.pumpAndSettle();
      },
      "the system back": () async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      },
    };

    var count = 0;
    for (final entry in closers.entries) {
      count++;
      await harness.tap(tester, find.text(tr.onSetTakesAccess));
      await harness.tap(tester, find.text(tr.onSetTakesSegmentSounds));
      await harness.tap(tester, find.text(tr.onSetNewSoundOnly));
      await tester.tap(find.text(ocptSoundOnlyKindLabel(tr, OcptSoundOnlyKind.ambience)));
      await harness.pumpUntil(
        tester,
        () => find.byType(OcptOnSetSoundOnlySheet).evaluate().isNotEmpty,
      );
      await tester.enterText(find.byType(TextField), "Hall ${entry.key}");
      await tester.pump();

      // Closed before the typing paused: the label must still be written.
      await entry.value();
      await harness.pumpUntil(
        tester,
        () => find.byType(OcptOnSetSoundOnlySheet).evaluate().isEmpty,
      );

      final takes = await harness.readTakes();
      expect(takes.map((take) => take.label), contains("Hall ${entry.key}"));
      expect(takes.where((take) => take.isImprovisedSoundOnly), hasLength(count));
    }
  });
}
