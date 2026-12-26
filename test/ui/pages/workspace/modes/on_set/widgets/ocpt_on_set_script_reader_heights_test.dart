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
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_script_reader.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_script_text.dart';

/// French lines that break after a hyphen, and names too long for a narrow column.
const _sceneText =
    "INT. BUREAU - JOUR\n\n"
    "L'après-midi, l'arrière-boutique du rez-de-chaussée est au sous-sol.\n\n"
    "MARIE-CHRISTINE (V.O.)\n(peut-être pour elle-même)\n"
    "Est-ce que vous-même avez-vous dit peut-être, c'est-à-dire avant-hier ?\n\n"
    "L'ASSISTANTE SOCIALE (OFF)\n(à contre-cœur)\n"
    "Rendez-vous au porte-à-porte, là-bas, vis-à-vis du garde-fou.\n\n"
    "Elle sort.\n";

/// The script of [_sceneText], every block of it in the passage of the shot shown.
OcptOnSetScript _script() {
  final layout = OcptScriptWordLayout.of(sceneId: "scene-1", sceneText: _sceneText);
  final blocks = layout.blocks.skip(1).toList();

  return OcptOnSetScript(
    sequences: const [OcptOnSetScriptSequence(sceneId: "scene-1", heading: "1 · INT. BUREAU")],
    items: [
      const OcptOnSetScriptHeadingItem(sequenceIndex: 0, label: "1 · INT. BUREAU"),
      for (final (index, block) in blocks.indexed)
        OcptOnSetScriptBlockItem(
          sequenceIndex: 0,
          block: block,
          printed: ocptOnSetScriptPrintedOf(block),
          isPassage: true,
          isPassageStart: index == 0,
        ),
    ],
    state: OcptOnSetScriptState.passage,
    passageItemIndex: 1,
    openingItemIndex: 0,
    shotRank: 1,
    shotCount: 1,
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

/// Run the tests of the heights of the text reader.
void main() {
  setUpAll(_loadFont);

  for (final width in [360.0, 390.0, 480.0]) {
    for (final size in OcptOnSetTextSize.values) {
      testWidgets("no block prints over the next at $width px, size ${size.name}", (tester) async {
        tester.view.physicalSize = Size(width, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: ocpt_theme.ocptTheme.darkThemeData,
            localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
            supportedLocales: Tr.delegate.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(size.scale)),
              child: child!,
            ),
            home: Scaffold(
              body: OcptOnSetScriptReader(
                script: _script(),
                passageLabel: "Shot 1/1",
                onViewChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final texts = find.descendant(
          of: find.byType(ListView),
          matching: find.byWidgetPredicate(
            (widget) => widget is RichText && widget.text.toPlainText().length > 8,
          ),
        );
        final rects = [
          for (final element in texts.evaluate().skip(2))
            tester.getRect(find.byElementPredicate((candidate) => candidate == element)),
        ];
        expect(rects.length, greaterThan(6));
        final blockGap = 14 * size.scale * 0.8;
        for (var index = 1; index < rects.length; index++) {
          // Each block starts one gap under the one before: the rule of the passage, as tall as
          // the block, stays beside its lines.
          expect(
            rects[index].top - rects[index - 1].bottom,
            closeTo(blockGap, 1),
            reason: "block $index",
          );
        }
      });
    }
  }
}
