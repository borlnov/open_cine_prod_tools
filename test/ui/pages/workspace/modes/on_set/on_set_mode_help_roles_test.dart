// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_help_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import 'on_set_scenarios_test_doubles.dart';

/// The first of the days far in the future: the mode opens on it.
final _day = DateTime(2099, 3);

/// Run the scenarios tying what the help of the on-set mode says to what the mode offers, role by
/// role.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Mount the mode as [role], the first shot being shot and a take of it saved.
  Future<void> open(WidgetTester tester, OcptOnSetRole role) async {
    await harness.propertiesManager.onSetRole.store(role);
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    await harness.mount(tester);
  }

  /// Open the help from the menu of the toolbar.
  Future<void> openHelp(WidgetTester tester) async {
    await harness.tap(tester, find.byIcon(Icons.more_vert));
    await harness.tap(tester, find.text(harness.trOf(tester).modeHelpMenuEntry));
  }

  /// The label of the big button of the bar for [role], which the mode and the help both draw.
  String gestureOf(WidgetTester tester, OcptOnSetRole role) {
    final tr = harness.trOf(tester);

    return switch (OcptOnSetHelpKind.of(role)) {
      OcptOnSetHelpKind.scriptSupervisor || OcptOnSetHelpKind.director => tr.onSetTimerStart,
      OcptOnSetHelpKind.devices when role == OcptOnSetRole.sound => tr.onSetSoundOnlyGesture,
      OcptOnSetHelpKind.devices || OcptOnSetHelpKind.trades => tr.onSetContinuityPhoto,
    };
  }

  group('what a tap in Next up does', () {
    for (final role in OcptOnSetRole.values) {
      testWidgets('as ${role.name}, the help says what the screen offers', (tester) async {
        await open(tester, role);
        final tr = harness.trOf(tester);
        final designates = OcptOnSetHelpKind.of(role).designates;

        await harness.tap(tester, find.text(tr.onSetNextUpTitle).last);
        await harness.tap(tester, find.byType(OcptOnSetRowFrame).at(2));
        final offered = find.text(tr.onSetMakeCurrent).evaluate().isNotEmpty;

        await openHelp(tester);
        final claimed = find.textContaining(tr.onSetMakeCurrent).evaluate().isNotEmpty;

        expect(offered, designates);
        expect(claimed, offered);
        expect(dialog, findsOneWidget);
      });
    }
  });

  group('the pictures of the shot', () {
    for (final size in const [Size(390, 844), Size(1400, 900)]) {
      for (final role in OcptOnSetRole.values) {
        testWidgets('${role.name} at ${size.width}: page 1 says where the panels are', (
          tester,
        ) async {
          await harness.propertiesManager.onSetRole.store(role);
          final shotIds = await harness.seedShots(2);
          final dayId = await harness.seedDayWithShots(_day, shotIds);
          await harness.designate(dayId, shotIds.first);
          await harness.seedPanel(shotIds.first);
          await harness.seedFloorPlan(shotIds.first);
          await harness.mount(tester, size: size);
          final tr = harness.trOf(tester);
          final isWide = size.width > 1000;
          final sentences = {
            OcptOnSetRole.director: tr.onSetHelpShotPicturesDirector,
            OcptOnSetRole.setAndProps: tr.onSetHelpShotPicturesSetAndProps(
              tr.onSetPrepSegmentPrepare,
            ),
          };
          // What the mounted mode itself shows the role.
          final shows = find.byType(OcptOnSetStoryboardStrip).evaluate().isNotEmpty;
          expect(find.byType(OcptOnSetFloorPlan).evaluate().isNotEmpty, shows);
          // The director of photography is shown them too, which page 1 of the help of the roles
          // that judge a take does not tell.
          expect(shows, sentences.containsKey(role) || role == OcptOnSetRole.cinematographer);
          final expected = shows && role != OcptOnSetRole.cinematographer
              ? (isWide ? tr.onSetHelpShotPicturesWide : sentences[role])
              : null;

          await openHelp(tester);

          for (final sentence in [...sentences.values, tr.onSetHelpShotPicturesWide]) {
            expect(
              find.descendant(of: dialog, matching: find.textContaining(sentence)),
              sentence == expected ? findsOneWidget : findsNothing,
            );
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('the pages follow the role', () {
    for (final role in OcptOnSetRole.values) {
      testWidgets('${role.name}: the take page and the bar page match the screen', (tester) async {
        await open(tester, role);
        final tr = harness.trOf(tester);
        final kind = OcptOnSetHelpKind.of(role);
        final gesture = gestureOf(tester, role);

        // What the mode itself offers the role.
        final bar = find.byType(OcptOnSetBottomBar);
        final modeHasVerdicts = find.byType(OcptOnSetVerdictButton).evaluate().isNotEmpty;
        expect(
          find.descendant(of: bar, matching: find.textContaining(gesture)).evaluate().isNotEmpty ||
              find.textContaining(gesture).evaluate().isNotEmpty,
          isTrue,
          reason: 'the mode offers $gesture to ${role.name}',
        );

        await openHelp(tester);
        final next = find.text(tr.modeHelpNextAction);

        // Page 2, the take.
        await harness.tap(tester, next);
        final drawsVerdicts = find
            .descendant(of: dialog, matching: find.byType(OcptOnSetVerdictButton))
            .evaluate()
            .isNotEmpty;
        expect(
          drawsVerdicts,
          kind != OcptOnSetHelpKind.trades && kind != OcptOnSetHelpKind.director,
        );
        if (kind == OcptOnSetHelpKind.scriptSupervisor) {
          expect(modeHasVerdicts, isTrue);
        }
        if (kind == OcptOnSetHelpKind.trades || kind == OcptOnSetHelpKind.director) {
          expect(modeHasVerdicts, isFalse);
        }

        // Page 3, the bar: it names the same big button as the screen, and draws it.
        await harness.tap(tester, next);
        expect(find.descendant(of: dialog, matching: find.textContaining(gesture)), findsWidgets);
        expect(
          find.descendant(of: dialog, matching: find.byType(OcptOnSetBottomBar)),
          findsOneWidget,
        );
        await harness.tap(tester, next);

        // Page 4, the day: the sentence about the cards is for the roles that note their own.
        expect(
          find.descendant(of: dialog, matching: find.textContaining(tr.onSetHelpDayBodyCards)),
          kind == OcptOnSetHelpKind.devices ? findsOneWidget : findsNothing,
        );
        await harness.tap(tester, find.text(tr.modeHelpDoneAction));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
