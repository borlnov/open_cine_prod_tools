// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_script.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_script_text.dart';

import 'ocpt_on_set_rules_test_doubles.dart';

/// The two sequences of the screenplay the tests read.
const _first = "INT. KITCHEN - DAY\n\nSam enters.\n\nSAM\nHello there.\n";

/// The second sequence of the screenplay.
const _second = "EXT. GARDEN - NIGHT\n\nAction two.\n";

/// The whole screenplay.
const _text = "$_first\n$_second";

/// Run the tests of the rules recomposing an episode for the text reader.
void main() {
  final secondStart = _first.length + 1;

  OcptOnSetScript script({List<String> shotIds = const ["shot-1"], String? shotId = "shot-1"}) {
    final shots = [
      onSetRuleShot(
        id: "shot-1",
        ranges: [onSetRuleRange("scene-1", _first.indexOf("SAM\n"), _first.length - 1)],
      ),
      onSetRuleShot(id: "shot-2"),
      onSetRuleShot(id: "shot-sound", soundOnlyKind: OcptSoundOnlyKind.ambience),
    ];
    final list = onSetRuleShotList([
      onSetRuleSequence(
        sceneId: "scene-1",
        number: "1",
        heading: "INT. KITCHEN - DAY",
        charStart: 0,
        charEnd: _first.length,
        shots: shots,
      ),
      onSetRuleSequence(
        sceneId: "scene-2",
        number: "2",
        heading: "EXT. GARDEN - NIGHT",
        charStart: secondStart,
        charEnd: _text.length,
        shots: [onSetRuleShot(id: "shot-3", sceneId: "scene-2")],
      ),
    ]);

    return ocptOnSetScriptOf(
      shotList: list,
      fountainText: _text,
      shot: shotId == null ? null : list.shotsById[shotId],
      printedOf: ocptOnSetScriptPrintedOf,
    );
  }

  test("every sequence is a heading then its blocks, the heading line itself not repeated", () {
    final result = script();

    expect(result.sequences.map((sequence) => sequence.heading), [
      "1 · INT. KITCHEN - DAY",
      "2 · EXT. GARDEN - NIGHT",
    ]);
    expect(result.items.whereType<OcptOnSetScriptHeadingItem>(), hasLength(2));
    final printed = [
      for (final item in result.items.whereType<OcptOnSetScriptBlockItem>()) item.printed,
    ];
    expect(printed, ["Sam enters.", "SAM", "Hello there.", "Action two."]);
  });

  test("the blocks the shot covers are its passage, and the reader opens on the first", () {
    final result = script();

    expect(result.state, OcptOnSetScriptState.passage);
    final marked = [
      for (final item in result.items.whereType<OcptOnSetScriptBlockItem>())
        if (item.isPassage) item.printed,
    ];
    expect(marked, ["SAM", "Hello there."]);
    expect(result.passageItemIndex, 2);
    expect(result.openingItemIndex, 2);
    expect(result.passageEndItemIndex, 3);
    expect((result.items[2] as OcptOnSetScriptBlockItem).isPassageStart, isTrue);
    expect((result.items[3] as OcptOnSetScriptBlockItem).isPassageStart, isFalse);
  });

  test("the shot is ranked among the image shots of its sequence, sound-only takes apart", () {
    expect(script().shotRank, 1);
    expect(script().shotCount, 2);
    expect(script(shotId: "shot-2").shotRank, 2);
    expect(script(shotId: "shot-sound").shotRank, isNull);
  });

  test("a shot with no coverage opens on the start of its sequence", () {
    final result = script(shotId: "shot-3");

    expect(result.state, OcptOnSetScriptState.noCoverage);
    expect(result.passageItemIndex, isNull);
    expect(result.openingItemIndex, result.headingItemIndexOf(1));
    expect(result.items.whereType<OcptOnSetScriptBlockItem>().any((i) => i.isPassage), isFalse);
  });

  test("a shot whose sequence was deleted opens at the top", () {
    final list = onSetRuleShotList([
      onSetRuleSequence(
        sceneId: "scene-1",
        number: "1",
        heading: "INT. KITCHEN - DAY",
        charStart: 0,
        charEnd: _first.length,
        shots: const [],
      ),
    ]);
    final orphan = onSetRuleShot(id: "orphan", sceneId: null);

    final result = ocptOnSetScriptOf(
      shotList: list,
      fountainText: _first,
      shot: orphan,
      printedOf: ocptOnSetScriptPrintedOf,
    );

    expect(result.state, OcptOnSetScriptState.sequenceDeleted);
    expect(result.openingItemIndex, 0);
  });

  test("an episode with no sequence is empty", () {
    final result = ocptOnSetScriptOf(
      shotList: onSetRuleShotList(const []),
      fountainText: "",
      shot: null,
      printedOf: ocptOnSetScriptPrintedOf,
    );

    expect(result.state, OcptOnSetScriptState.emptyEpisode);
    expect(result.items, isEmpty);
  });

  test("a range reaching past the text is read as far as the text goes", () {
    final list = onSetRuleShotList([
      onSetRuleSequence(
        sceneId: "scene-1",
        number: "1",
        heading: "INT. KITCHEN - DAY",
        charStart: 0,
        charEnd: 9999,
        shots: [onSetRuleShot(id: "shot-1")],
      ),
    ]);

    final result = ocptOnSetScriptOf(
      shotList: list,
      fountainText: _first,
      shot: list.shotsById["shot-1"],
      printedOf: ocptOnSetScriptPrintedOf,
    );

    expect(result.items.whereType<OcptOnSetScriptBlockItem>(), isNotEmpty);
  });

  group("ocptOnSetScriptLineCount", () {
    test("wraps at spaces and cuts a word longer than the column", () {
      expect(ocptOnSetScriptLineCount("", 10), 1);
      expect(ocptOnSetScriptLineCount("one two", 10), 1);
      expect(ocptOnSetScriptLineCount("one two three", 10), 2);
      expect(ocptOnSetScriptLineCount("abcdefghijklmnopqrst", 10), 2);
      expect(ocptOnSetScriptLineCount("abcdefghijk", 10), 2);
      expect(ocptOnSetScriptLineCount("a\nb", 10), 2);
    });
  });

  group("OcptOnSetScriptGeometry", () {
    test("gives every item an offset that starts where the one before ends", () {
      final result = script();
      final geometry = OcptOnSetScriptGeometry.of(
        script: result,
        columns: 20,
        lineHeight: 10,
        blockGap: 4,
        headingHeight: 48,
      );

      expect(geometry.offsetOf(0), 0);
      expect(geometry.heightOf(0), 48);
      expect(geometry.offsetOf(1), 48);
      // "Sam enters." fits one line of 20 columns.
      expect(geometry.heightOf(1), 14);
      expect(geometry.offsetOf(2), 62);
      expect(geometry.totalHeight, geometry.offsetOf(result.items.length - 1) + 14);
    });

    test("a narrower text wraps to more lines, so it is taller", () {
      final result = script();
      double total(int columns) => OcptOnSetScriptGeometry.of(
        script: result,
        columns: columns,
        lineHeight: 10,
        blockGap: 4,
        headingHeight: 48,
      ).totalHeight;

      expect(total(6), greaterThan(total(40)));
    });
  });
}
