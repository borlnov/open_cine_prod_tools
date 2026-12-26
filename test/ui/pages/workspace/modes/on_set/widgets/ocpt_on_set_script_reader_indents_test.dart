// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_layout.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_script.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_script_reader.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_script_text.dart';

/// A sequence with an action line, a cue, a parenthetical and a line.
const _sceneText =
    "INT. HOUSE - DAY\n\n"
    "Ross walks in.\n\n"
    "MARGUERITE\n(quietly)\nI thought you had already left for the station.\n";

/// The script of [_sceneText], with nothing marked as a passage.
OcptOnSetScript _script() {
  final layout = OcptScriptWordLayout.of(sceneId: "scene-1", sceneText: _sceneText);

  return OcptOnSetScript(
    sequences: const [OcptOnSetScriptSequence(sceneId: "scene-1", heading: "1 · INT. HOUSE")],
    items: [
      const OcptOnSetScriptHeadingItem(sequenceIndex: 0, label: "1 · INT. HOUSE"),
      for (final block in layout.blocks.skip(1))
        OcptOnSetScriptBlockItem(
          sequenceIndex: 0,
          block: block,
          printed: ocptOnSetScriptPrintedOf(block),
          isPassage: false,
          isPassageStart: false,
        ),
    ],
    state: OcptOnSetScriptState.noCoverage,
    passageItemIndex: null,
    openingItemIndex: 0,
    shotRank: null,
    shotCount: 0,
  );
}

/// Load Courier Prime, the test font being far wider than the one the reader draws with.
Future<void> _loadFont() async {
  final loader = FontLoader("CourierPrime");
  for (final weight in ["Regular", "Bold"]) {
    loader.addFont(
      Future.value(
        ByteData.sublistView(
          File("assets/fonts/courier_prime/CourierPrime-$weight.ttf").readAsBytesSync(),
        ),
      ),
    );
  }
  await loader.load();
}

/// Pump the reader [width] wide, its text scaled by [textScale].
Future<void> _pumpReader(WidgetTester tester, {required double width, double textScale = 1}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: ocpt_theme.ocptTheme.darkThemeData,
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: OcptOnSetScriptReader(script: _script(), passageLabel: null, onViewChanged: (_) {}),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Get the left edge of the block whose text starts with [text].
double _leftOf(WidgetTester tester, String text) =>
    tester.getTopLeft(find.textContaining(text, findRichText: true).first).dx;

/// Run the tests of the indents of the text reader.
void main() {
  setUpAll(_loadFont);

  // The sizes of the mode replace the scale of the system: 1.3 is the largest.
  for (final (width, textScale) in [(390.0, 1.0), (390.0, 1.15), (390.0, 1.3), (1200.0, 1.0)]) {
    testWidgets("indents a speech at $width px, text scale $textScale", (tester) async {
      await _pumpReader(tester, width: width, textScale: textScale);

      final action = _leftOf(tester, "Ross walks");
      final line = _leftOf(tester, "I thought");
      final parenthetical = _leftOf(tester, "(quietly)");
      final cue = _leftOf(tester, "MARGUERITE");

      expect(line, greaterThan(action + 20));
      expect(parenthetical, greaterThan(line + 10));
      expect(cue, greaterThan(parenthetical + 10));
      expect(cue, lessThan(width / 2));
    });
  }
}
