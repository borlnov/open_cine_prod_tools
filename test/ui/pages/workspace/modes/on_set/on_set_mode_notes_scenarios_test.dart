// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_sheet.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// Run the scenarios of the notes of a take in the on-set mode, which drive it from outside through
/// a real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Seed a take of the current shot, with [cameras] cameras, and mount the mode.
  Future<String> openOnATake(WidgetTester tester, {int cameras = 1}) async {
    final shotIds = await harness.seedShots(1);
    await (harness.database.update(harness.database.ocptShotsTable)
          ..where((table) => table.id.equals(shotIds.first)))
        .write(const OcptShotsTableCompanion(isMos: Value(true)));
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    final takeId = await harness.seedTake(dayId, shotIds.first);
    final media = harness.projectsManager.onSetMediaService;
    for (var index = 1; index < cameras; index++) {
      await media
          .createCamera(database: harness.database, takeId: takeId, label: 'Cam $index')
          .okOrFail;
    }
    await harness.mount(tester);

    return takeId;
  }

  /// Read the live tags of the database.
  Future<List<OcptTakeTagRow>> readTags() async {
    final rows = await harness.database.select(harness.database.ocptTakeTagsTable).get();

    return [
      for (final row in rows)
        if (!row.isDeleted) row,
    ];
  }

  testWidgets('a note is added from the take screen and shows on it, then is taken off', (
    tester,
  ) async {
    await openOnATake(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetNotesAdd));
    expect(find.byType(OcptOnSetNotesSheet), findsOneWidget);

    await tester.tap(find.text(tr.onSetTagPhraseFalseStart));
    await harness.pumpUntil(tester, () => find.byType(InputChip).evaluate().isNotEmpty);
    expect((await readTags()).single.phraseKey, ocptFalseStartPhraseKey);

    // Back on the take screen, the tag shows, with its cross.
    await harness.tap(tester, find.byTooltip(tr.onSetSheetCloseTooltip));
    expect(find.text(tr.onSetTagPhraseFalseStart), findsOneWidget);
  });

  testWidgets('a camera is asked for an image tag only when the take has two', (tester) async {
    await openOnATake(tester, cameras: 2);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetNotesAdd));
    await harness.tap(tester, find.text(tr.onSetTagFamilyImage));
    await tester.tap(find.text(tr.onSetTagPhraseBlur));
    await tester.pumpAndSettle();

    expect(find.text(tr.onSetNotesWhichCamera), findsOneWidget);
    expect(await readTags(), isEmpty);
    await harness.tap(tester, find.text(tr.onSetNotesAllCameras));
    await harness.pumpUntil(tester, () => find.text(tr.onSetNotesWhichCamera).evaluate().isEmpty);
    final tag = (await readTags()).single;
    expect(tag.phraseKey, 'blur');
    expect(tag.family, OcptTakeTagFamily.image);
    expect(tag.deviceId, isNull);
  });

  testWidgets('a take with one camera is not asked which one', (tester) async {
    await openOnATake(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetNotesAdd));
    await harness.tap(tester, find.text(tr.onSetTagFamilyImage));
    await tester.tap(find.text(tr.onSetTagPhraseBlur));
    await harness.pumpUntil(tester, () => find.text(tr.onSetNotesWhichCamera).evaluate().isEmpty);

    expect(find.text(tr.onSetNotesWhichCamera), findsNothing);
    expect((await readTags()).single.phraseKey, 'blur');
  });

  testWidgets('the take screen with two rows of tags still fits a phone without scrolling', (
    tester,
  ) async {
    final takeId = await openOnATake(tester);
    for (final key in ['falseStart', 'incomplete', 'framing', 'blur', 'reflection']) {
      await harness.projectsManager.onSetTagsService
          .addTag(
            database: harness.database,
            takeId: takeId,
            choice: OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!),
          )
          .okOrFail;
    }
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    expect(find.text(tr.onSetNotesAdd), findsOneWidget);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final button = tester.getRect(find.text(tr.onSetNotesAdd));
    expect(button.bottom, lessThan(screen.height));
    expect(tester.takeException(), isNull);
    // No scrollable of the body is able to scroll.
    for (final position in tester.widgetList<Scrollable>(find.byType(Scrollable))) {
      final maxExtent = position.controller?.position.maxScrollExtent ?? 0;
      expect(maxExtent, 0);
    }
  });
}
