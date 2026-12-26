// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_layout.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_side_segment.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_overlays.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_prep_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_area.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_side_column.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_wide_day.dart';

import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// The size of a phone.
const _phone = Size(390, 844);

/// The size of a tablet held upright.
const _portrait = Size(820, 1180);

/// The size of a tablet held sideways, or of a window of a desktop.
const _landscape = Size(1180, 820);

/// The size of a large window of a desktop.
const _desktop = Size(1920, 1080);

/// The side segments, with the words of their buttons.
String _segmentLabel(Tr tr, OcptOnSetSideSegment segment) => switch (segment) {
  OcptOnSetSideSegment.text => tr.onSetTextAccess,
  OcptOnSetSideSegment.continuity => tr.onSetContinuityAccess,
  OcptOnSetSideSegment.takes => tr.onSetTakesAccess,
};

/// Get the words of the central gesture of [role] on a shot that has one take.
String _gestureLabel(Tr tr, OcptOnSetRole role) => switch (role) {
  OcptOnSetRole.scriptSupervisor || OcptOnSetRole.director => tr.onSetAddTake(2),
  OcptOnSetRole.sound => tr.onSetSoundOnlyGesture,
  OcptOnSetRole.cinematographer ||
  OcptOnSetRole.production ||
  OcptOnSetRole.hairMakeUpCostume ||
  OcptOnSetRole.setAndProps => tr.onSetContinuityPhoto,
};

/// Tell whether [role] prepares what follows, which has its continuity in the right column first.
bool _prepares(OcptOnSetRole role) =>
    role == OcptOnSetRole.production ||
    role == OcptOnSetRole.hairMakeUpCostume ||
    role == OcptOnSetRole.setAndProps;

/// Run the scenarios of the three layouts of the on-set mode, for each of its seven roles.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day of two shots, the first one being shot with one take, store [role] and mount the
  /// mode on a surface of [size]. The set of the first shot has a floor plan when [hasFloorPlan].
  Future<void> open(
    WidgetTester tester,
    OcptOnSetRole role,
    Size size, {
    bool hasFloorPlan = false,
    bool hasPanel = false,
  }) async {
    await harness.propertiesManager.onSetRole.store(role);
    final shotIds = await harness.seedShots(2);
    if (hasFloorPlan) {
      await harness.seedFloorPlan(shotIds.first);
    }
    if (hasPanel) {
      await harness.seedPanel(shotIds.first);
    }
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.seedTake(dayId, shotIds.first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    await harness.mount(tester, size: size);
  }

  /// Find [text] among the children of [of].
  Finder within(Finder of, String text) => find.descendant(of: of, matching: find.text(text));

  /// Find the segment button of the right column called [label].
  Finder sideSegment(String label) =>
      within(find.byType(SegmentedButton<OcptOnSetSideSegment>), label);

  /// Get the segment the right column shows.
  OcptOnSetSideSegment shownSegment(WidgetTester tester) => tester
      .widget<SegmentedButton<OcptOnSetSideSegment>>(
        find.byType(SegmentedButton<OcptOnSetSideSegment>),
      )
      .selected
      .single;

  test('the width of the area chooses the layout', () {
    expect(OcptOnSetLayout.ofWidth(390), OcptOnSetLayout.phone);
    expect(OcptOnSetLayout.ofWidth(719.9), OcptOnSetLayout.phone);
    expect(OcptOnSetLayout.ofWidth(720), OcptOnSetLayout.portrait);
    expect(OcptOnSetLayout.ofWidth(1099.9), OcptOnSetLayout.portrait);
    expect(OcptOnSetLayout.ofWidth(1100), OcptOnSetLayout.landscape);
  });

  for (final role in OcptOnSetRole.values) {
    group('the ${role.name}', () {
      testWidgets('keeps the phone column and its bottom bar at 390', (tester) async {
        await open(tester, role, _phone);

        expect(find.byType(OcptOnSetBottomBar), findsOneWidget);
        expect(find.byType(OcptOnSetSideColumn), findsNothing);
        expect(find.byType(OcptOnSetWideDay), findsNothing);
        expect(tester.getSize(find.byType(OcptOnSetShotBanner)).width, lessThanOrEqualTo(390));
      });

      testWidgets('takes the full width at 820, and opens a panel as a drawer beside the shot', (
        tester,
      ) async {
        await open(tester, role, _portrait);
        final tr = harness.trOf(tester);

        expect(find.byType(OcptOnSetBottomBar), findsOneWidget);
        expect(find.byType(OcptOnSetWideDay), findsNothing);
        expect(tester.getSize(find.byType(OcptOnSetShotBanner)).width, _portrait.width);
        expect(find.byType(OcptOnSetDrawer), findsNothing);

        await harness.tap(tester, within(find.byType(OcptOnSetBottomBar), tr.onSetTextAccess));

        final drawer = tester.getRect(find.byKey(const ValueKey('on-set-drawer-surface')));
        final banner = tester.getRect(find.byType(OcptOnSetShotBanner));
        // The banner keeps the whole width and the drawer starts under it.
        expect(drawer.width, ocptOnSetDrawerWidthOf(_portrait.width));
        expect(drawer.width, lessThanOrEqualTo(_portrait.width * 0.6 + 0.5));
        expect(drawer.right, _portrait.width);
        expect(banner.left, 0);
        expect(banner.width, _portrait.width);
        expect(drawer.top, greaterThanOrEqualTo(banner.bottom));
        expect(find.byType(OcptOnSetShotArea), findsOneWidget);
        // No scrim covers the shot, and its controls all sit left of the drawer.
        expect(find.byKey(const ValueKey('on-set-sheet-scrim')), findsNothing);
        final controls = find.descendant(
          of: find.byType(OcptOnSetShotArea),
          matching: find.byWidgetPredicate(
            (widget) => widget is FilledButton || widget is OutlinedButton,
          ),
        );
        for (final element in controls.evaluate()) {
          final rect = tester.getRect(find.byWidget(element.widget));
          if (rect.top >= banner.bottom) {
            expect(rect.right, lessThanOrEqualTo(drawer.left + 0.5), reason: '$role');
          }
        }

        // The bottom bar keeps its five targets, and a second touch closes the drawer.
        await harness.tap(tester, within(find.byType(OcptOnSetBottomBar), tr.onSetTextAccess));
        expect(find.byType(OcptOnSetDrawer), findsNothing);
      });

      testWidgets('opens three columns at 1180, with no bottom bar', (tester) async {
        await open(tester, role, _landscape);
        final tr = harness.trOf(tester);

        expect(find.byType(OcptOnSetBottomBar), findsNothing);
        expect(find.byType(OcptOnSetWideDay), findsOneWidget);
        expect(tester.getSize(find.byType(OcptOnSetNextUpPanel)).width, 280);
        expect(tester.getSize(find.byType(OcptOnSetSideColumn)).width, 380);
        expect(within(find.byType(OcptOnSetNextUpPanel), tr.onSetNextUpTitle), findsOneWidget);
        expect(find.byTooltip(tr.onSetSheetCloseTooltip), findsNothing);

        // The central gesture sits at the head of the centre, 64 px high, never greyed.
        final gesture = find.ancestor(
          of: within(find.byType(OcptOnSetShotArea), _gestureLabel(tr, role)),
          matching: find.byType(FilledButton),
        );
        expect(gesture, findsOneWidget);
        expect(tester.getSize(gesture).height, 64);
        expect(tester.widget<FilledButton>(gesture).onPressed, isNotNull);
        expect(
          tester.getRect(gesture).top,
          lessThan(tester.getRect(find.byType(OcptOnSetShotBanner)).bottom),
        );

        // The right column opens on the continuity for the trades that prepare, else on the text.
        expect(
          shownSegment(tester),
          _prepares(role) ? OcptOnSetSideSegment.continuity : OcptOnSetSideSegment.text,
        );
        for (final segment in [
          OcptOnSetSideSegment.takes,
          OcptOnSetSideSegment.continuity,
          OcptOnSetSideSegment.text,
        ]) {
          await harness.tap(tester, sideSegment(_segmentLabel(tr, segment)));
          expect(shownSegment(tester), segment);
        }
      });

      testWidgets('lays the body of the role out as the wide centre asks at 1180', (tester) async {
        await open(tester, role, _landscape);

        final hasLog = role == OcptOnSetRole.scriptSupervisor || role == OcptOnSetRole.director;
        expect(
          find.descendant(
            of: find.byType(OcptOnSetShotArea),
            matching: find.byType(OcptOnSetTakesSheet),
          ),
          hasLog ? findsOneWidget : findsNothing,
        );
        // The log under the body lists the takes of the shot alone, the right column the rest.
        expect(
          find.descendant(
            of: find.byType(OcptOnSetShotArea),
            matching: find.text(harness.trOf(tester).onSetTakesSegmentSequence),
          ),
          findsNothing,
        );
        expect(find.byType(OcptOnSetPrepSegments), findsNothing);
      });

      testWidgets('opens a sheet as a centred 480 px window with a scrim at 1180', (tester) async {
        await open(tester, role, _landscape);
        final tr = harness.trOf(tester);

        await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));

        expect(find.byType(OcptOnSetWindow), findsOneWidget);
        expect(find.byType(ModalBarrier), findsWidgets);
        final sheet = tester.getRect(find.byType(OcptOnSetDaySheet));
        expect(sheet.width, 480);
        expect(sheet.center.dx, closeTo(_landscape.width / 2, 0.5));
        expect(find.byType(OcptOnSetWideDay), findsOneWidget);
        expect(find.byType(OcptOnSetSideColumn), findsOneWidget);

        await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
        expect(find.byType(OcptOnSetWindow), findsNothing);
      });

      for (final way in ['the Escape key', 'the system back']) {
        testWidgets('closes the window at 1180 by $way, which then closes nothing more', (
          tester,
        ) async {
          await open(tester, role, _landscape);
          final tr = harness.trOf(tester);
          await harness.tap(tester, find.byTooltip(tr.onSetDayChipTooltip));
          expect(find.byType(OcptOnSetWindow), findsOneWidget);

          if (way == 'the Escape key') {
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          } else {
            await tester.binding.handlePopRoute();
          }
          await tester.pumpAndSettle();

          expect(find.byType(OcptOnSetWindow), findsNothing);
          expect(find.byType(OcptOnSetWideDay), findsOneWidget);
        });
      }

      testWidgets('widens the right column by its edge, never past half of the area', (
        tester,
      ) async {
        await open(tester, role, _landscape);
        final handle = find.byKey(const ValueKey('on-set-side-handle'));

        await tester.drag(handle, const Offset(-100, 0));
        await tester.pumpAndSettle();
        // The first pixels of a drag are the touch slop and do not move the edge.
        expect(
          tester.getSize(find.byType(OcptOnSetSideColumn)).width,
          moreOrLessEquals(480, epsilon: 24),
        );

        await tester.drag(handle, const Offset(-900, 0));
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(OcptOnSetSideColumn)).width, _landscape.width / 2);

        await tester.drag(handle, const Offset(2000, 0));
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(OcptOnSetSideColumn)).width, 380);
      });
    });
  }

  group('the preparing trades', () {
    for (final role in [OcptOnSetRole.hairMakeUpCostume, OcptOnSetRole.setAndProps]) {
      for (final size in [_phone, _portrait]) {
        testWidgets('${role.name} keep their two segments at ${size.width.toInt()}', (
          tester,
        ) async {
          await open(tester, role, size);

          expect(find.byType(OcptOnSetPrepSegments), findsOneWidget);
        });
      }
    }
  });

  group('the centre of the roles that see the pictures of the shot', () {
    /// Get the columns of the body, from left to right.
    Finder columns() => find.descendant(
      of: find.byType(OcptOnSetShotArea),
      matching: find.byType(OcptOnSetRoleColumn),
    );

    for (final role in [
      OcptOnSetRole.cinematographer,
      OcptOnSetRole.director,
      OcptOnSetRole.setAndProps,
    ]) {
      for (final size in [_landscape, _desktop]) {
        testWidgets('${role.name} takes the whole width with no floor plan at ${size.width}', (
          tester,
        ) async {
          await open(tester, role, size, hasPanel: true);

          final centre = tester.getRect(find.byType(OcptOnSetShotArea));
          expect(columns(), findsOneWidget);
          expect(tester.getSize(columns()).width, centre.width);
        });
      }

      testWidgets('${role.name} keeps the whole width at 1180, the floor plan in the column', (
        tester,
      ) async {
        await open(tester, role, _landscape, hasFloorPlan: true, hasPanel: true);

        final centre = tester.getRect(find.byType(OcptOnSetShotArea));
        expect(columns(), findsOneWidget);
        expect(tester.getSize(columns()).width, centre.width);
        expect(tester.getSize(find.byType(OcptOnSetFloorPlan)).height, 360);
      });

      testWidgets('${role.name} splits in two at 1920, the pictures in the right half', (
        tester,
      ) async {
        await open(tester, role, _desktop, hasFloorPlan: true, hasPanel: true);

        final centre = tester.getRect(find.byType(OcptOnSetShotArea));
        expect(columns(), findsNWidgets(2));
        expect(tester.getRect(columns().first).right, lessThanOrEqualTo(centre.center.dx));
        if (role == OcptOnSetRole.cinematographer) {
          expect(
            tester.getRect(find.byType(OcptOnSetDeviceVerdictRow).first).right,
            lessThan(centre.center.dx),
          );
        }
        expect(tester.getRect(find.byType(OcptOnSetFloorPlan)).left, greaterThan(centre.center.dx));
        expect(
          tester.getRect(find.byType(OcptOnSetStoryboardStrip)).left,
          greaterThan(centre.center.dx),
        );
      });
    }

    testWidgets('keeps the floor plan under the cameras of the cinematographer at 1180', (
      tester,
    ) async {
      await open(tester, OcptOnSetRole.cinematographer, _landscape, hasFloorPlan: true);

      expect(
        tester.getTopLeft(find.byType(OcptOnSetFloorPlan)).dy,
        greaterThan(tester.getBottomLeft(find.byType(OcptOnSetDeviceVerdictRow).first).dy),
      );
    });
  });
}
