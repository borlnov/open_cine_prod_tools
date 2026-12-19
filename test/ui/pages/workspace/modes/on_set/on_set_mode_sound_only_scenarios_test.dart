// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_kinds_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Run the scenarios of the sound-only takes improvised in the on-set mode, which drive it from
/// outside through a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a day holding one designated shot and mount the mode.
  Future<({String dayId, String shotId})> openOnCurrentShot(WidgetTester tester) async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.mount(tester);

    return (dayId: dayId, shotId: shotIds.first);
  }

  /// Open the takes sheet, on its sound-only segment.
  Future<void> openSoundOnlySegment(WidgetTester tester) async {
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTakesAccess));
    await harness.tap(tester, find.text(tr.onSetTakesSegmentSounds));
  }

  testWidgets("a sound only is made from the takes sheet and shows its sheet at once", (
    tester,
  ) async {
    await openOnCurrentShot(tester);
    final tr = harness.trOf(tester);

    await openSoundOnlySegment(tester);
    expect(find.text(tr.onSetSoundOnlyEmpty), findsOneWidget);

    await harness.tap(tester, find.text(tr.onSetNewSoundOnly));
    expect(find.byType(OcptOnSetSoundOnlyKindsSheet), findsOneWidget);
    expect(find.text(tr.onSetSoundOnlyTitle(1)), findsOneWidget);
    expect(find.text(tr.onSetSoundOnlyKindsHintLines), findsOneWidget);

    await tester.tap(find.text(ocptSoundOnlyKindLabel(tr, OcptSoundOnlyKind.ambience)));
    await harness.pumpUntil(
      tester,
      () => find.byType(OcptOnSetSoundOnlySheet).evaluate().isNotEmpty,
    );

    final takes = await harness.readTakes();
    expect(takes, hasLength(1));
    expect(takes.single.isImprovisedSoundOnly, isTrue);
    expect(takes.single.soundOnlyKind, OcptSoundOnlyKind.ambience);
    // An ambience has no script verdict, in its sheet.
    expect(
      find.descendant(
        of: find.byType(OcptOnSetSoundOnlySheet),
        matching: find.text(tr.onSetVerdictGood),
      ),
      findsNothing,
    );
    // Nothing is known of a set or a location here, so it is attached to nothing yet.
    expect(find.text(tr.onSetSoundOnlyAttachedToNothing), findsOneWidget);
    expect(find.text(tr.onSetSoundOnlyAttach), findsOneWidget);
  });

  testWidgets("lines carry a verdict, and the take is not a take of the shot", (tester) async {
    final ids = await openOnCurrentShot(tester);
    final tr = harness.trOf(tester);

    await openSoundOnlySegment(tester);
    await harness.tap(tester, find.text(tr.onSetNewSoundOnly));
    await tester.tap(find.text(ocptSoundOnlyKindLabel(tr, OcptSoundOnlyKind.wildLines)));
    await harness.pumpUntil(
      tester,
      () => find.byType(OcptOnSetSoundOnlySheet).evaluate().isNotEmpty,
    );

    final sheet = find.byType(OcptOnSetSoundOnlySheet);
    expect(find.descendant(of: sheet, matching: find.text(tr.onSetVerdictGood)), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text(tr.onSetCircled)), findsOneWidget);
    // The lines are proposed on the current shot, without counting among its takes: the next take
    // of the shot is still the first.
    final take = (await harness.readTakes()).single;
    expect(take.shotId, ids.shotId);
    expect(
      find.descendant(of: find.byType(OcptOnSetBottomBar), matching: find.text(tr.onSetTimerStart)),
      findsOneWidget,
    );
  });
}
