// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_all_shots_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_note_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Run the scenarios of the continuity view, its note sheet and the "All shots" sheet, which drive
/// the on-set mode from outside through a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed two shots on the first sequence, two notes (one on the sequence, one on the second shot)
  /// and mount the mode on the first shot, returning the shot ids and the id of the sequence.
  Future<({List<String> shotIds, String sceneId})> openWithNotes(WidgetTester tester) async {
    final shotIds = await harness.seedShots(2);
    final snapshot = await harness.projectsManager.shotListService
        .loadShotList(
          database: harness.database,
          screenplayId: harness.screenplayId,
          episodeNumber: null,
        )
        .valueOrFail;
    final sceneId = snapshot.sequences.whereType<OcptSceneShotSequence>().first.sceneId;
    final notes = harness.projectsManager.onSetNotesService;
    await notes
        .createNote(
          database: harness.database,
          sceneId: sceneId,
          topic: OcptOnSetTopic.setDressing,
          body: "Curtains stay closed",
        )
        .okOrFail;
    await notes
        .createNote(
          database: harness.database,
          shotId: shotIds[1],
          topic: OcptOnSetTopic.props,
          body: "Mug in the left hand",
        )
        .okOrFail;
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.mount(tester);

    return (shotIds: shotIds, sceneId: sceneId);
  }

  testWidgets('the continuity sheet groups the notes of the sequence by topic, shot code in grey', (
    tester,
  ) async {
    await openWithNotes(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetContinuityAccess));

    expect(find.byType(OcptOnSetContinuitySheet), findsOneWidget);
    expect(find.text(tr.onSetContinuityTitle("1")), findsOneWidget);
    expect(find.text(tr.onSetTopicSetDressing), findsOneWidget);
    expect(find.text(tr.onSetTopicProps), findsOneWidget);
    expect(find.text("Curtains stay closed"), findsOneWidget);
    expect(find.text("Mug in the left hand"), findsOneWidget);
    expect(find.text(tr.onSetContinuityNote), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera), findsNothing);
  });

  testWidgets('the Note sheet defaults to this shot, saves, and the note appears', (tester) async {
    await openWithNotes(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityAccess));

    await harness.tap(tester, find.text(tr.onSetContinuityNote));

    expect(find.byType(OcptOnSetNoteSheet), findsOneWidget);
    final segments = tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>));
    expect(segments.selected, {false});
    expect(find.text(tr.onSetNoteScopeShot(1, 2)), findsOneWidget);

    await tester.enterText(find.byType(TextField), "Scarf on the left");
    await tester.pump();
    await harness.tap(tester, find.text(tr.onSetNoteSave));
    await harness.pumpUntil(tester, () => find.text("Scarf on the left").evaluate().isNotEmpty);

    expect(find.byType(OcptOnSetNoteSheet), findsNothing);
    expect(find.text("Scarf on the left"), findsOneWidget);
  });

  testWidgets('a note about another shot of the sequence names that shot in its segment', (
    tester,
  ) async {
    await openWithNotes(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityAccess));

    await harness.tap(tester, find.text("Mug in the left hand"));

    final segments = tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>));
    expect(segments.selected, {false});
    expect(find.text(tr.onSetNoteScopeShot(2, 2)), findsOneWidget);
    expect(find.text(tr.onSetNoteScopeShot(1, 2)), findsNothing);
  });

  testWidgets('a note is deleted only after the confirm dialog', (tester) async {
    await openWithNotes(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityAccess));
    await harness.tap(tester, find.text("Mug in the left hand"));

    await harness.tap(tester, find.text(tr.onSetNoteDelete));
    expect(find.text(tr.onSetDeleteNoteTitle), findsOneWidget);
    await harness.tap(tester, find.text(tr.onSetCancelAction));
    expect(find.byType(OcptOnSetNoteSheet), findsOneWidget);

    await harness.tap(tester, find.text(tr.onSetNoteDelete));
    await harness.tap(tester, find.text(tr.onSetDeleteNoteAction));
    await harness.pumpUntil(tester, () => find.text("Mug in the left hand").evaluate().isEmpty);

    expect(find.text("Mug in the left hand"), findsNothing);
  });

  testWidgets('the magnifier opens All shots, which lists the sequence and consults a shot', (
    tester,
  ) async {
    await openWithNotes(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetContinuityAccess));

    await harness.tap(
      tester,
      find.descendant(
        of: find.byType(OcptOnSetSheetFrame),
        matching: find.byTooltip(tr.onSetAllShotsTooltip),
      ),
    );

    expect(find.byType(OcptOnSetAllShotsSheet), findsOneWidget);
    // "Shot only" is on by default and nothing was shot yet.
    expect(find.text(tr.onSetAllShotsEmpty), findsOneWidget);

    await harness.tap(tester, find.text(tr.onSetAllShotsShotOnly));
    expect(find.text(tr.onSetAllShotsEmpty), findsNothing);
    expect(find.byType(OcptOnSetListRow), findsNWidgets(2));

    await harness.tap(tester, find.byType(OcptOnSetListRow).last);

    expect(find.byType(OcptOnSetAllShotsSheet), findsNothing);
    expect(find.byType(OcptOnSetContinuitySheet), findsOneWidget);
  });
}
