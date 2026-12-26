// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_word_layout.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_coverage_range.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_coverage_dialog.dart';

/// A scene with a heading, an action line long enough to wrap, a speech and a dual dialogue.
const _sceneText =
    "INT. HOUSE - DAY\n\n"
    "Ross walks into the kitchen and looks at the empty table for a while.\n\n"
    "MARGUERITE\n(quietly)\nI thought you had already left for the station.\n\n"
    "ROSS\nFirst line here.\n\nKIM ^\nSecond line there.";

/// The layout of [_sceneText].
final _layout = OcptScriptWordLayout.of(sceneId: "scene-1", sceneText: _sceneText);

/// A router manager counting how often it was asked to close a route.
class _RecordingRouterManager extends OcptRouterManager {
  /// How often [pop] was asked.
  int pops = 0;

  /// Count the request, there is no route to pop.
  @override
  void pop<Y extends Object?>([Y? result]) => pops++;
}

/// Build a range covering the whole block at [index].
OcptShotCoverageRange _rangeOf(int index) => OcptShotCoverageRange(
  id: "range-$index",
  sceneId: "scene-1",
  startOffset: _layout.blocks[index].startOffset,
  endOffset: _layout.blocks[index].endOffset,
  coveredTextDigest: "irrelevant-for-this-test",
  isStale: false,
);

/// Get the index of the block whose first word is [text].
int _blockStartingWith(String text) => _layout.blocks.indexWhere(
  (block) => block.words.isNotEmpty && block.words.first.text.startsWith(text),
);

/// Pump the dialog on a window of [size], its text scaled by [textScale].
Future<void> _pumpDialog(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  void Function(int, int)? onWordTapped,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: ocpt_theme.ocptTheme.lightThemeData,
      localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
      supportedLocales: Tr.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: OcptShotCoverageDialog(
          shotCode: "1/3",
          sequenceHeading: "INT. HOUSE - DAY",
          layout: _layout,
          pageSetup: const OcptPageSetup.standard(),
          ownRanges: [_rangeOf(_blockStartingWith("First"))],
          otherShotsRanges: {
            "1/2": [_rangeOf(_blockStartingWith("Ross"))],
          },
          pendingAnchor: null,
          onWordTapped: onWordTapped ?? (_, __) {},
          onClearAll: () {},
          onAnchorCancelled: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Load the app's own fonts, the test font being far wider than the ones the app draws with.
Future<void> _loadFonts() async {
  for (final (family, path) in [
    ("CourierPrime", "assets/fonts/courier_prime/CourierPrime"),
    ("Roboto", "assets/fonts/roboto/Roboto"),
  ]) {
    final loader = FontLoader(family);
    for (final weight in ["Regular", "Bold"]) {
      loader.addFont(
        Future.value(ByteData.sublistView(File("$path-$weight.ttf").readAsBytesSync())),
      );
    }
    await loader.load();
  }
}

/// The white paper sheet of the dialog.
Finder _sheet() =>
    find.byWidgetPredicate((widget) => widget is Material && widget.color == Colors.white);

/// Run the tests of [OcptShotCoverageDialog] on a phone.
void main() {
  late _RecordingRouterManager router;

  setUpAll(() async {
    OcptGlobalManager.instance;
    await _loadFonts();
  });

  setUp(() async {
    final managers = globalGetIt();
    if (managers.isRegistered<OcptRouterManager>()) {
      await managers.unregister<OcptRouterManager>();
    }
    router = _RecordingRouterManager();
    managers.registerSingleton<OcptRouterManager>(router);
  });

  for (final textScale in [1.0, 1.3]) {
    testWidgets("fills a phone, its indents halved, at text scale $textScale", (tester) async {
      await _pumpDialog(tester, size: const Size(390, 844), textScale: textScale);

      expect(tester.getSize(_sheet()).width, 390);

      final action = tester.getTopLeft(find.text("walks ")).dx;
      final actionStart = tester.getTopLeft(find.text("Ross ")).dx;
      final cue = tester.getTopLeft(find.text("MARGUERITE")).dx;
      final line = tester.getTopLeft(find.text("I ")).dx;
      final parenthetical = tester.getTopLeft(find.text("(quietly)")).dx;

      expect(action, greaterThan(actionStart));
      expect(line, greaterThan(actionStart));
      expect(parenthetical, greaterThan(line));
      expect(cue, greaterThan(parenthetical));
      // Halved, a speech starts well within the first third of the screen.
      expect(line, lessThan(390 / 3));
    });

    testWidgets("stacks a dual dialogue at text scale $textScale", (tester) async {
      await _pumpDialog(tester, size: const Size(390, 844), textScale: textScale);

      final ross = tester.getTopLeft(find.text("ROSS"));
      final kim = tester.getTopLeft(find.text("KIM "));
      final first = tester.getTopLeft(find.text("First "));

      expect(kim.dx, closeTo(ross.dx, 1));
      expect(kim.dy, greaterThan(first.dy));
      expect(find.text("Also covered by 1/2"), findsOneWidget);
    });
  }

  testWidgets("gives a speech twenty-five characters a line or more on a phone", (tester) async {
    await _pumpDialog(tester, size: const Size(390, 844));

    final speech = _layout.blocks.firstWhere(
      (block) => block.words.isNotEmpty && block.words.first.text == "I",
    );
    final start = tester.getTopLeft(find.text("I "));
    var end = start.dx;
    for (final word in speech.words) {
      // The last word of the block carries no space after it.
      for (final text in [word.text, "${word.text} "]) {
        for (var i = 0; i < find.text(text).evaluate().length; i++) {
          final rect = tester.getRect(find.text(text).at(i));
          if ((rect.top - start.dy).abs() < 1 && rect.right > end) {
            end = rect.right;
          }
        }
      }
    }
    final glyph = tester.getSize(find.text("I ")).width / 2;
    expect(end - start.dx, greaterThan(glyph * 25));
  });

  testWidgets("still reports the clicked word and closes on a phone", (tester) async {
    final clicks = <(int, int)>[];
    await _pumpDialog(
      tester,
      size: const Size(390, 844),
      onWordTapped: (start, end) => clicks.add((start, end)),
    );

    await tester.tap(find.text("First "));
    final word = _layout.blocks[_blockStartingWith("First")].words.first;
    expect(clicks, [(word.startOffset, word.endOffset)]);

    await tester.tap(find.byIcon(Icons.close));
    expect(router.pops, 1);
  });

  testWidgets("keeps the printed page on a desktop window", (tester) async {
    await _pumpDialog(tester, size: const Size(1200, 900));

    expect(tester.getSize(_sheet()).width, greaterThan(600));
    expect(tester.getTopLeft(find.text("KIM ")).dy, tester.getTopLeft(find.text("ROSS")).dy);
    expect(
      tester.getTopLeft(find.text("I ")).dx - tester.getTopLeft(_sheet()).dx,
      greaterThan(150),
    );
  });
}
