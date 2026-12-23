// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_live_band.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The first of the days far in the future: the mode opens on it.
final _day = DateTime(2099, 3);

/// Find the central gesture of the bar, named [label].
Finder _gesture(String label) =>
    find.descendant(of: find.byType(OcptOnSetBottomBar), matching: find.text(label));

/// Run the scenarios of the first take of a shot and of the central gesture, which drive the
/// on-set mode from outside through a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day holding [shotCount] shots, designate the first one when [isDesignated], and mount
  /// the mode for [role] at [size].
  Future<({String dayId, List<String> shotIds})> open(
    WidgetTester tester, {
    int shotCount = 2,
    bool isDesignated = true,
    int takeCount = 0,
    OcptOnSetRole role = OcptOnSetRole.scriptSupervisor,
    Size size = const Size(390, 844),
    Future<void> Function(List<String> shotIds)? prepare,
  }) async {
    final shotIds = await harness.seedShots(shotCount);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    if (isDesignated) {
      await harness.designate(dayId, shotIds.first);
    }
    for (var index = 0; index < takeCount; index++) {
      await harness.seedTake(dayId, shotIds.first);
    }
    await prepare?.call(shotIds);
    await harness.propertiesManager.onSetRole.store(role);
    await harness.mount(tester, size: size);

    return (dayId: dayId, shotIds: shotIds);
  }

  /// Let the real database answer until [isDone] holds.
  Future<void> until(WidgetTester tester, bool Function() isDone) =>
      harness.pumpUntil(tester, isDone);

  /// Mark every shot of [shotIds] as shot, which validates them.
  Future<void> validate(Iterable<String> shotIds) async {
    for (final shotId in shotIds) {
      await harness.projectsManager.shotListService
          .updateShot(
            database: harness.database,
            shotId: shotId,
            status: const Value(OcptShotStatus.shot),
          )
          .okOrFail;
    }
  }

  /// Open a read-only preview of the project as it is.
  Future<void> preview() async {
    final version = await harness.projectsManager
        .createProjectVersion(name: "v1", note: "")
        .maybeValueOrFail;
    expect((await harness.projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
  }

  group("the first take of the shot being shot", () {
    testWidgets("is shown complete and ready to the script supervisor, written by nothing", (
      tester,
    ) async {
      await open(tester);
      final tr = harness.trOf(tester);
      // The pending take is read once the mode is loaded.
      await until(tester, () => find.text(tr.onSetTakeTitle(1)).evaluate().length > 1);

      final body = find.byType(OcptOnSetBody);
      expect(find.descendant(of: body, matching: find.text(tr.onSetTakeTitle(1))), findsOneWidget);
      expect(find.descendant(of: body, matching: find.text("0:00")), findsOneWidget);
      expect(find.text(tr.onSetNoTake), findsNothing);
      expect(find.descendant(of: body, matching: find.text(tr.onSetTimerStart)), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, tr.onSetVerdictGood), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, tr.onSetVerdictNoGood), findsOneWidget);
      expect(find.text(tr.onSetCircled), findsOneWidget);
      // The devices line shows the lines the take would carry; the note button is there.
      expect(find.text(tr.onSetNotesAdd), findsOneWidget);
      expect(find.text(tr.onSetDevicesLineToVerify(2)), findsOneWidget);
      // Neither a way to delete it nor a take to go back to.
      await tester.tap(find.byTooltip(tr.onSetTakeMenuTooltip));
      await tester.pumpAndSettle();
      expect(find.text(tr.onSetDeleteTake), findsNothing);
      expect(find.text(tr.onSetTakeSkipTo), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      // Looking wrote nothing.
      expect(await harness.readTakes(), isEmpty);
    });

    testWidgets("the bar offers Start, which creates the take and times it", (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await until(tester, () => _gesture(tr.onSetTimerStart).evaluate().isNotEmpty);

      expect(_gesture(tr.onSetAddTake(1)), findsNothing);
      await tester.tap(_gesture(tr.onSetTimerStart));
      await until(tester, () => find.text(tr.onSetTimerStop).evaluate().isNotEmpty);

      final takes = await harness.readTakes();
      expect(takes, hasLength(1));
      expect(takes.single.takeNumber, 1);
      // Once saved, the bar goes on to the next take as before.
      await until(tester, () => _gesture(tr.onSetAddTake(2)).evaluate().isNotEmpty);
      expect(_gesture(tr.onSetAddTake(2)), findsOneWidget);
    });

    testWidgets("a verdict pressed on it creates the take judged", (tester) async {
      await open(tester);
      final tr = harness.trOf(tester);
      await until(
        tester,
        () => find.widgetWithText(OutlinedButton, tr.onSetVerdictGood).evaluate().isNotEmpty,
      );

      await tester.tap(find.widgetWithText(OutlinedButton, tr.onSetVerdictGood));
      await until(
        tester,
        () => find.widgetWithText(FilledButton, tr.onSetVerdictGood).evaluate().isNotEmpty,
      );

      final takes = await harness.readTakes();
      expect(takes.single.verdict, OcptTakeVerdict.good);
    });

    testWidgets("is written by the lens the cinematographer types on it", (tester) async {
      await open(tester, role: OcptOnSetRole.cinematographer);
      final tr = harness.trOf(tester);
      await until(tester, () => find.text(tr.onSetStripLensEmpty).evaluate().isNotEmpty);
      expect(await harness.readTakes(), isEmpty);

      await harness.tap(tester, find.text(tr.onSetStripLensEmpty).first);
      await tester.enterText(find.byType(TextField), '50 mm');
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.onSetSaveAction));
      await until(tester, () => find.text('50 mm').evaluate().isNotEmpty);

      expect(await harness.readTakes(), hasLength(1));
      expect(find.text('50 mm'), findsWidgets);
    });

    for (final role in [
      OcptOnSetRole.director,
      OcptOnSetRole.cinematographer,
      OcptOnSetRole.sound,
    ]) {
      testWidgets("is shown to the ${role.name}", (tester) async {
        await open(tester, role: role);
        final tr = harness.trOf(tester);
        await until(tester, () => find.text(tr.onSetTakeTitle(1)).evaluate().isNotEmpty);

        expect(find.byType(OcptOnSetRoleNoTake), findsNothing);
        expect(find.text(tr.onSetNoTake), findsNothing);
        expect(await harness.readTakes(), isEmpty);
      });
    }

    testWidgets("the director's bar offers Start as the script supervisor's does", (tester) async {
      await open(tester, role: OcptOnSetRole.director);
      final tr = harness.trOf(tester);
      await until(tester, () => _gesture(tr.onSetTimerStart).evaluate().isNotEmpty);

      await tester.tap(_gesture(tr.onSetTimerStart));
      await until(tester, () => _gesture(tr.onSetAddTake(2)).evaluate().isNotEmpty);

      expect(await harness.readTakes(), hasLength(1));
    });

    testWidgets("comes back when the last take is deleted", (tester) async {
      await open(tester, takeCount: 1);
      final tr = harness.trOf(tester);
      await until(tester, () => _gesture(tr.onSetAddTake(2)).evaluate().isNotEmpty);

      await tester.tap(find.byTooltip(tr.onSetTakeMenuTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.onSetDeleteTake));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.onSetDeleteTakeAction));
      await until(tester, () => _gesture(tr.onSetTimerStart).evaluate().isNotEmpty);

      expect(await harness.readTakes(), isEmpty);
      expect(find.text(tr.onSetNoTake), findsNothing);
    });

    testWidgets("is not shown for a validated shot, which says it has no take", (tester) async {
      await open(tester, shotCount: 1, prepare: validate);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetNoTake), findsOneWidget);
      expect(_gesture(tr.onSetTimerStart), findsNothing);
    });

    testWidgets("is not shown under a read-only preview, which has no current shot", (
      tester,
    ) async {
      // The shot being shot of a day is not part of a version, so a preview has none: the rule
      // that withholds the first take under a preview is read by its own test.
      await open(tester, prepare: (_) => preview(), size: const Size(1280, 800));
      final tr = harness.trOf(tester);

      expect(_gesture(tr.onSetTimerStart), findsNothing);
      expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group("with no shot being shot", () {
    testWidgets("the empty area offers to shoot the first shot left, or to pick another", (
      tester,
    ) async {
      final ids = await open(tester, isDesignated: false);
      final tr = harness.trOf(tester);
      final first = (await harness.readShots()).firstWhere((shot) => shot.id == ids.shotIds.first);
      final shoot = tr.onSetShootGesture(ocptShotCodeLabelOf(tr, first));

      expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
      expect(find.widgetWithText(FilledButton, shoot), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, tr.onSetPickAnotherShot), findsOneWidget);
      // The bar's central gesture says the same.
      expect(_gesture(shoot), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, tr.onSetPickAnotherShot));
      await tester.pumpAndSettle();
      expect(find.byType(OcptOnSetRowFrame), findsWidgets);
      expect(await harness.readActiveShots(), isEmpty);
    });

    testWidgets("shooting makes the first shot left the current one", (tester) async {
      final ids = await open(tester, isDesignated: false);
      final tr = harness.trOf(tester);

      await tester.tap(find.byKey(const ValueKey('on-set-shoot-first-left')));
      await until(tester, () => find.text(tr.onSetNoCurrentShot).evaluate().isEmpty);

      expect((await harness.readActiveShots())[ids.dayId]!.shotId, ids.shotIds.first);
    });

    testWidgets("the bar's gesture shoots the first shot that is neither validated nor shot", (
      tester,
    ) async {
      final ids = await open(
        tester,
        isDesignated: false,
        prepare: (shotIds) => validate([shotIds.first]),
      );
      final tr = harness.trOf(tester);
      final second = (await harness.readShots()).firstWhere((shot) => shot.id == ids.shotIds.last);

      final gesture = _gesture(tr.onSetShootGesture(ocptShotCodeLabelOf(tr, second)));
      expect(gesture, findsOneWidget);
      await tester.tap(gesture);
      await until(tester, () => find.text(tr.onSetNoCurrentShot).evaluate().isEmpty);

      expect((await harness.readActiveShots())[ids.dayId]!.shotId, ids.shotIds.last);
    });

    testWidgets("nothing left to shoot leaves the second button alone", (tester) async {
      await open(tester, isDesignated: false, prepare: validate);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.widgetWithText(OutlinedButton, tr.onSetPickAnotherShot), findsOneWidget);
    });

    testWidgets("is the same for the director", (tester) async {
      await open(tester, isDesignated: false, role: OcptOnSetRole.director);

      expect(find.byType(FilledButton), findsOneWidget);
    });

    testWidgets("offers only the list to the cinematographer", (tester) async {
      await open(tester, isDesignated: false, role: OcptOnSetRole.cinematographer);
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.widgetWithText(OutlinedButton, tr.onSetPickAnotherShot), findsOneWidget);
    });

    testWidgets("under a read-only preview no shoot gesture exists", (tester) async {
      await open(
        tester,
        isDesignated: false,
        prepare: (_) => preview(),
        size: const Size(1280, 800),
      );
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets("the wide layout shoots from the empty area and shows no list button", (
      tester,
    ) async {
      await open(tester, isDesignated: false, size: const Size(1280, 800));
      final tr = harness.trOf(tester);

      expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, tr.onSetPickAnotherShot), findsNothing);
    });
  });

  group("looking at a shot with no shot being shot", () {
    testWidgets("has no live band and no Live gesture, and offers to shoot the shot", (
      tester,
    ) async {
      final ids = await open(tester, isDesignated: false);
      final tr = harness.trOf(tester);
      final viewed = (await harness.readShots()).firstWhere((shot) => shot.id == ids.shotIds.last);

      await tester.tap(find.text(tr.onSetNextUpTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(OcptOnSetRowFrame).at(2));
      await tester.pumpAndSettle();

      expect(find.byType(OcptOnSetLiveBand), findsNothing);
      expect(find.text(tr.onSetBackToLive), findsNothing);
      expect(_gesture(tr.onSetShootGesture(ocptShotCodeLabelOf(tr, viewed))), findsOneWidget);
      // The body keeps the way to make it the current shot, filled and at the top.
      expect(find.widgetWithText(FilledButton, tr.onSetMakeCurrent), findsOneWidget);
      expect(find.text(tr.onSetNoTake), findsOneWidget);
      final makeCurrentTop = tester.getTopLeft(find.text(tr.onSetMakeCurrent)).dy;
      expect(makeCurrentTop, lessThan(tester.getTopLeft(find.text(tr.onSetNoTake)).dy));

      await tester.tap(_gesture(tr.onSetShootGesture(ocptShotCodeLabelOf(tr, viewed))));
      await until(tester, () => find.text(tr.onSetNoCurrentShot).evaluate().isEmpty);
      expect((await harness.readActiveShots())[ids.dayId]!.shotId, ids.shotIds.last);
    });

    testWidgets("keeps the live band and the Live gesture while a shot is being shot", (
      tester,
    ) async {
      await open(tester);
      final tr = harness.trOf(tester);

      await tester.tap(find.text(tr.onSetNextUpTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(OcptOnSetRowFrame).at(2));
      await tester.pumpAndSettle();

      expect(find.byType(OcptOnSetLiveBand), findsOneWidget);
      expect(_gesture(tr.onSetBackToLive), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, tr.onSetMakeCurrent), findsOneWidget);
    });
  });

  group("the central button and the empty area", () {
    testWidgets("the central word is whole and the icon above it when the room is narrow", (
      tester,
    ) async {
      await open(tester, isDesignated: false, size: const Size(320, 640));
      final tr = harness.trOf(tester);
      final first = (await harness.readShots()).first;
      final label = tr.onSetShootGesture(ocptShotCodeLabelOf(tr, first));

      final word = _gesture(label);
      expect(word, findsOneWidget);
      final button = find.ancestor(of: word, matching: find.byType(OcptOnSetControl)).first;
      final icon = find.descendant(of: button, matching: find.byIcon(Icons.videocam_outlined));
      expect(icon, findsOneWidget);
      // The icon sits above the word, and the button keeps the height of the accesses beside it.
      expect(tester.getBottomLeft(icon).dy, lessThanOrEqualTo(tester.getTopLeft(word).dy));
      expect(tester.getSize(button).height, OcptOnSetMetrics.touch.large);
      // Whole: the word is drawn inside its button, never cut.
      final rect = tester.getRect(word);
      expect(tester.getRect(button).contains(rect.topLeft), isTrue);
      expect(tester.getRect(button).contains(rect.bottomRight), isTrue);
    });

    testWidgets("the title of the empty area has room above the first button", (tester) async {
      await open(tester, isDesignated: false);
      final tr = harness.trOf(tester);

      final title = tester.getRect(find.text(tr.onSetNoCurrentShot));
      final button = tester.getRect(find.byKey(const ValueKey('on-set-shoot-first-left')));

      expect(button.top - title.bottom, greaterThanOrEqualTo(16));
    });

    testWidgets("the first shot left is the first not validated, not to redo, with no take today", (
      tester,
    ) async {
      final ids = await open(
        tester,
        isDesignated: false,
        shotCount: 3,
        prepare: (shotIds) async {
          // The first shot has takes, but of another day: it is carried over and offered.
          final earlier = await harness.seedDay(DateTime(2099, 4));
          await harness.seedTake(earlier, shotIds.first);
          await harness.projectsManager.shotListService
              .updateShot(
                database: harness.database,
                shotId: shotIds[1],
                status: const Value(OcptShotStatus.retake),
              )
              .okOrFail;
        },
      );
      final tr = harness.trOf(tester);
      final first = (await harness.readShots()).firstWhere((shot) => shot.id == ids.shotIds.first);

      expect(
        find.widgetWithText(FilledButton, tr.onSetShootGesture(ocptShotCodeLabelOf(tr, first))),
        findsOneWidget,
      );
    });
  });
}
