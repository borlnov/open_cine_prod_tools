// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_script.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_sheet.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'on_set_scenarios_test_doubles.dart';

/// The day the mode opens on.
final _day = DateTime(2099, 3);

/// A first sequence long enough that its last lines are out of view of the short sheet.
final _longScreenplay =
    "INT. KITCHEN - DAY\n\n"
    "${List.generate(40, (index) => "Action line number $index.").join("\n\n")}\n\n"
    "SAM\nHello there.\n\n"
    "EXT. GARDEN - NIGHT\n\nAction two.\n";

/// Run the scenarios of the text view in the on-set mode, which drive it from outside through a
/// real project.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Replace the screenplay by [text], seed [shotCount] shots on its first sequence, cover the
  /// text of [covered] (from its start to its end) with the first one, put a take on it and mount
  /// the mode.
  Future<List<String>> openOnShots(
    WidgetTester tester, {
    String? text,
    String covered = "SAM\nHello",
    int shotCount = 2,
    bool isCovering = true,
    int current = 0,
    bool hasTake = true,
    bool hasCharacter = false,
    bool isDesignated = true,
    Size? size,
  }) async {
    if (text != null) {
      await harness.projectsManager.screenplayService
          .saveScreenplayText(
            database: harness.database,
            screenplayId: harness.screenplayId,
            fountainText: text,
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;
    }

    final shotIds = await harness.seedShots(shotCount);
    final snapshot = await harness.projectsManager.shotListService
        .loadShotList(
          database: harness.database,
          screenplayId: harness.screenplayId,
          episodeNumber: null,
        )
        .valueOrFail;
    final scene = snapshot.sequences.whereType<OcptSceneShotSequence>().first;
    final fountain = text ?? onSetScenarioScreenplay;
    final sceneText = fountain.substring(scene.charStart, scene.charEnd);
    if (isCovering) {
      final start = sceneText.indexOf(covered);
      await harness.projectsManager.shotCoverageService
          .addRange(
            database: harness.database,
            shotId: shotIds.first,
            sceneId: scene.sceneId,
            startOffset: start,
            endOffset: start + covered.length,
            sceneText: sceneText,
          )
          .valueOrFail;
    }

    if (hasCharacter) {
      final roles = await harness.database.select(harness.database.ocptRolesTable).get();
      final sam = roles.firstWhere((role) => role.name == "SAM");
      await harness.projectsManager.shotListService
          .attachCharacter(database: harness.database, shotId: shotIds.first, roleId: sam.id)
          .okOrFail;
    }

    final dayId = await harness.seedDayWithShots(_day, shotIds);
    if (isDesignated) {
      await harness.designate(dayId, shotIds[current]);
    }
    if (hasTake) {
      await harness.seedTake(dayId, shotIds[current]);
    }
    if (size == null) {
      await harness.mount(tester);
    } else {
      await harness.mount(tester, size: size, metrics: OcptOnSetMetrics.pointer, isMobile: false);
    }

    return shotIds;
  }

  testWidgets('the text opens on the passage of the shot, labelled, with no chip back to it', (
    tester,
  ) async {
    await openOnShots(tester, text: _longScreenplay);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetTextAccess));

    expect(find.byType(OcptOnSetTextSheet), findsOneWidget);
    expect(find.text("1 · INT. KITCHEN - DAY"), findsWidgets);
    // The long sequence starts with action lines the sheet opened past.
    expect(find.text("Action line number 0."), findsNothing);
    expect(find.text("HELLO THERE."), findsNothing);
    expect(find.textContaining("Hello there."), findsOneWidget);
    expect(find.text(tr.onSetScriptShotOf(1, 2)), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, tr.onSetScriptShotOf(1, 2)), findsNothing);
    expect(find.text(tr.onSetScriptNoteTextChange), findsOneWidget);
  });

  testWidgets('the chip back to the passage shows only once it is out of view', (tester) async {
    await openOnShots(tester, text: _longScreenplay);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTextAccess));
    final chip = find.widgetWithText(OutlinedButton, tr.onSetScriptShotOf(1, 2));

    await tester.drag(find.byType(ListView).last, const Offset(0, 4000));
    await tester.pumpAndSettle();

    expect(find.textContaining("Hello there."), findsNothing);
    expect(chip, findsOneWidget);

    await harness.tap(tester, chip);

    expect(chip, findsNothing);
    expect(find.textContaining("Hello there."), findsOneWidget);
  });

  testWidgets('a shot with no passage opens on the start of its sequence and says so', (
    tester,
  ) async {
    await openOnShots(tester, text: _longScreenplay, current: 1);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.onSetTextAccess));

    expect(find.text(tr.onSetScriptNoPassage), findsOneWidget);
    expect(find.text("Action line number 0."), findsOneWidget);
  });

  testWidgets('noting a change of the text tags the take, asks who, and names the character', (
    tester,
  ) async {
    await openOnShots(tester, hasCharacter: true);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTextAccess));

    await harness.tap(tester, find.text(tr.onSetScriptNoteTextChange));

    await harness.pumpUntil(
      tester,
      () => find.text(tr.onSetTagPhraseTextChanged).evaluate().isNotEmpty,
    );

    expect(find.text(tr.onSetTextChangeTitle(tr.onSetTakeTitle(1).toLowerCase())), findsOneWidget);
    expect(find.text(tr.onSetTagPhraseTextChanged), findsOneWidget);
    expect(find.text(tr.onSetTagPhraseLineForgotten), findsOneWidget);
    expect(find.text(tr.onSetTagPhraseTextError), findsNothing);

    await tester.tap(find.text(tr.onSetTagPhraseTextChanged));
    await harness.pumpUntil(tester, () => find.text(tr.onSetNotesWho).evaluate().isNotEmpty);
    expect(find.text(tr.onSetNotesWho), findsOneWidget);

    await tester.tap(find.text("SAM"));
    await harness.pumpUntil(tester, () => find.text(tr.onSetNotesWho).evaluate().isEmpty);

    final tags = (await harness.database.select(harness.database.ocptTakeTagsTable).get())
        .where((tag) => !tag.isDeleted)
        .toList();
    expect(tags.single.phraseKey, "textChanged");
    final roles = await harness.database.select(harness.database.ocptRolesTable).get();
    expect(tags.single.roleId, roles.firstWhere((role) => role.name == "SAM").id);
  });

  testWidgets('a change of the text noted on the ready take saves it with its tag', (tester) async {
    await openOnShots(tester, hasTake: false, hasCharacter: true);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTextAccess));

    await harness.tap(tester, find.text(tr.onSetScriptNoteTextChange));
    await harness.pumpUntil(
      tester,
      () => find.text(tr.onSetTagPhraseLineForgotten).evaluate().isNotEmpty,
    );
    expect(await harness.readTakes(), isEmpty);
    await tester.tap(find.text(tr.onSetTagPhraseLineForgotten));
    await harness.pumpUntil(tester, () => find.text(tr.onSetNotesWho).evaluate().isNotEmpty);
    await tester.tap(find.text("SAM"));
    await harness.pumpUntil(tester, () => find.text(tr.onSetNotesWho).evaluate().isEmpty);

    final takes = await harness.readTakes();
    expect(takes.single.takeNumber, 1);
    final tags = await harness.database.select(harness.database.ocptTakeTagsTable).get();
    expect(tags.single.takeId, takes.single.id);
  });

  testWidgets('a shot only looked at offers no note of a text change while it has no take', (
    tester,
  ) async {
    await openOnShots(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetNextUpTitle).last);
    await harness.tap(tester, find.textContaining("1/2").last);

    await harness.tap(tester, find.text(tr.onSetTextAccess));

    expect(find.byType(OcptOnSetTextSheet), findsOneWidget);
    expect(find.text(tr.onSetScriptNoteTextChange), findsNothing);
  });

  testWidgets('the column follows the shot shown, and stays put when only the text changes', (
    tester,
  ) async {
    await openOnShots(tester, text: _longScreenplay, size: const Size(1400, 900));
    final tr = harness.trOf(tester);
    expect(find.textContaining("Hello there."), findsOneWidget);
    expect(find.text("Action line number 0."), findsNothing);

    await harness.tap(
      tester,
      find.descendant(of: find.byType(OcptOnSetNextUpPanel), matching: find.textContaining("1/2")),
    );
    expect(find.text("Action line number 0."), findsOneWidget);
    expect(find.text(tr.onSetScriptNoPassage), findsOneWidget);

    // The reader was moved by hand: a new edition of the text leaves it where it is.
    final list = find.descendant(
      of: find.byType(OcptOnSetTextSheet),
      matching: find.byType(ListView),
    );
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
    final controller = tester.widget<ListView>(list).controller!;
    final offset = controller.offset;
    expect(offset, greaterThan(0));
    await harness.projectsManager.screenplayService
        .saveScreenplayText(
          database: harness.database,
          screenplayId: harness.screenplayId,
          fountainText: _longScreenplay.replaceFirst("Action two.", "Action three."),
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
    OcptOnSetTextSheet sheet() =>
        tester.widget<OcptOnSetTextSheet>(find.byType(OcptOnSetTextSheet));
    Iterable<String> printed() =>
        sheet().script.items.whereType<OcptOnSetScriptBlockItem>().map((item) => item.printed);
    final bloc = tester.element(find.byType(OcptOnSetTextSheet)).read<OcptOnSetBloc>();
    unawaited(bloc.reload(OcptOnSetReloadScope.values.toSet()));
    await harness.pumpUntil(tester, () => printed().contains("Action three."));
    expect(tester.widget<ListView>(list).controller, same(controller));
    expect(controller.offset, offset);
  });

  for (final size in [const Size(1400, 900), const Size(390, 844)]) {
    testWidgets('the passage reaches the top near the end of the text, at ${size.width}', (
      tester,
    ) async {
      final text = _longScreenplay.substring(0, _longScreenplay.indexOf("EXT. GARDEN"));
      await openOnShots(tester, text: text, size: size);
      if (size.width < 720) {
        await harness.tap(tester, find.text(harness.trOf(tester).onSetTextAccess));
      }

      final list = tester.getRect(
        find.descendant(of: find.byType(OcptOnSetTextSheet), matching: find.byType(ListView)),
      );
      // The passage starts with the name over the line, which is the last of the text.
      final top = tester.getRect(find.textContaining("SAM").last).top;
      expect(top - list.top, inInclusiveRange(0, 30));
    });
  }

  testWidgets('the column stays where it is read when the text size or the window changes', (
    tester,
  ) async {
    await openOnShots(tester, text: _longScreenplay, size: const Size(1400, 900));
    final bloc = tester.element(find.byType(OcptOnSetTextSheet)).read<OcptOnSetBloc>();
    double distanceToTop() {
      final list = find.descendant(
        of: find.byType(OcptOnSetTextSheet),
        matching: find.byType(ListView),
      );

      return tester.getRect(find.textContaining("SAM").last).top - tester.getRect(list).top;
    }

    expect(distanceToTop(), inInclusiveRange(0, 30));

    bloc.add(const OcptOnSetTextSizeSelectedEvent(textSize: OcptOnSetTextSize.extraLarge));
    await harness.pumpUntil(tester, () => bloc.state.textSize == OcptOnSetTextSize.extraLarge);
    await tester.pumpAndSettle();
    expect(distanceToTop(), inInclusiveRange(0, 40));

    tester.view.physicalSize = const Size(1120, 900) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(distanceToTop(), inInclusiveRange(0, 40));
  });

  testWidgets('the note of a text change is whole in the largest text size', (tester) async {
    await openOnShots(tester, size: const Size(1180, 820));
    final tr = harness.trOf(tester);
    final bloc = tester.element(find.byType(OcptOnSetTextSheet)).read<OcptOnSetBloc>();
    bloc.add(const OcptOnSetTextSizeSelectedEvent(textSize: OcptOnSetTextSize.extraLarge));
    await harness.pumpUntil(tester, () => bloc.state.textSize == OcptOnSetTextSize.extraLarge);
    await tester.pumpAndSettle();

    final label = find.text(tr.onSetScriptNoteTextChange);
    final button = find.ancestor(of: label, matching: find.byType(FilledButton));
    // The button is free to take the width of the column, not a share of it.
    final column = tester.getRect(find.byType(OcptOnSetTextSheet));
    expect(tester.getRect(button).width, greaterThan(column.width * 0.75));
  });

  testWidgets('nothing is said of a passage while no shot is shown', (tester) async {
    await openOnShots(tester, size: const Size(1400, 900), isDesignated: false);
    final tr = harness.trOf(tester);

    expect(find.byType(OcptOnSetTextSheet), findsOneWidget);
    expect(find.text(tr.onSetNoCurrentShot), findsOneWidget);
    expect(find.text(tr.onSetScriptNoPassage), findsNothing);
  });

  testWidgets('the sheet grows to the full height when its header is dragged up', (tester) async {
    await openOnShots(tester);
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.text(tr.onSetTextAccess));
    final before = tester.getSize(find.byType(OcptOnSetTextSheet)).height;

    await tester.drag(find.text("1 · INT. KITCHEN - DAY").first, const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(before, ocptOnSetTextSheetShortHeight);
    expect(tester.getSize(find.byType(OcptOnSetTextSheet)).height, greaterThan(before));
  });
}
