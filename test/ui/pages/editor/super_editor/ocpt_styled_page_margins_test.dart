// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_page_zoom.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_page_pagination.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_screenplay_editor.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_wysiwyg_codec.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';
import 'package:super_editor/super_editor.dart';
import 'package:super_editor/super_editor_test.dart';

import 'ocpt_styled_screenplay_editor_test_doubles.dart';

/// The title page the documents below open on, a Contact over two lines included.
const String _titlePage =
    "Title: The Long Night\n"
    "Credit: Written by\n"
    "Author: Jane Doe\n"
    "Draft date: 6 December 2026\n"
    "Contact:\n"
    "    12 Reel Street\n"
    "    Paris\n\n";

/// A body of some ten pages using every element a page is made of: scene headings, action
/// wrapping over several lines, cues, parentheticals, dialogue, transitions, centred text, a
/// forced page break and a dual-dialogue pair.
final String _body = [
  for (var scene = 1; scene <= 30; scene++)
    "INT. ROOM $scene - DAY\n\n"
        "She walks across the room and opens the window, looking down at the street below for a "
        "long while before she finally turns back to face him.\n\n"
        "BOB\n"
        "(quietly)\n"
        "I never thought it would end like this, not after everything we went through.\n\n"
        "ALICE\n"
        "Neither did I.\n\n"
        "${scene % 7 == 0 ? "> THE END OF A CHAPTER <\n\n===\n\n" : ""}"
        "${scene % 9 == 0 ? "BOB\nNow.\n\nALICE ^\nNever.\n\n" : ""}"
        "CUT TO:\n\n",
].join();

/// The zooms the page is checked at: every step the user can pick, and two that only fit to width
/// gives, between steps.
const List<double> _zooms = [...OcptPageZoom.steps, 0.58, 1.37];

/// The tolerance, in logical pixels, on where a line of text lands.
const double _tolerance = 1;

/// Load the Courier Prime the app bundles, under the family the editor asks for: the test
/// environment otherwise typesets everything in its own test font, whose line height happens to
/// hide the rounding this file is about.
Future<void> _loadCourierPrime() async {
  ByteData fontFile(String style) => ByteData.sublistView(
    File("assets/fonts/courier_prime/CourierPrime-$style.ttf").readAsBytesSync(),
  );
  final loader = FontLoader(ocptMonospaceFontFamily)
    ..addFont(Future.value(fontFile("Regular")))
    ..addFont(Future.value(fontFile("Bold")))
    ..addFont(Future.value(fontFile("Italic")))
    ..addFont(Future.value(fontFile("BoldItalic")));
  await loader.load();
}

/// Pump a styled editor with page simulation on, showing [text] at [zoom].
Future<void> _pumpPage(WidgetTester tester, String text, double zoom) async {
  tester.view.physicalSize = const Size(3000, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    testWrap(
      OcptStyledScreenplayEditor(
        text: text,
        pageSetup: const OcptPageSetup.standard(),
        isPageSimulationEnabled: true,
        areSceneNumbersVisible: false,
        isSpellCheckVisible: false,
        zoom: zoom,
        onTextChanged: (_) {},
        onCaretLineChanged: (_) {},
        jumpRequest: null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Find the global top edge of the first painted sheet, the page simulation's background painter
/// being private to its own library.
double _firstSheetTop(WidgetTester tester) => tester
    .getRect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter.runtimeType.toString() == "OcptPageSheetsPainter",
      ),
    )
    .top;

/// Get the global vertical extent of [node]'s text, from the top of its first line to the bottom of
/// its last one.
({double top, double bottom}) _textExtentOf(DocumentLayout documentLayout, TextNode node) {
  Rect caretRectAt(int offset) => documentLayout.getRectForPosition(
    DocumentPosition(
      nodeId: node.id,
      nodePosition: TextNodePosition(offset: offset),
    ),
  )!;
  final first = caretRectAt(0);
  final last = caretRectAt(node.text.length);

  return (
    top: documentLayout.getGlobalOffsetFromDocumentOffset(first.topLeft).dy,
    bottom: documentLayout.getGlobalOffsetFromDocumentOffset(last.bottomLeft).dy,
  );
}

/// Check, on the page [tester] shows at [zoom], that every simulated page keeps its margins: the
/// first line of every page sits on its sheet's top margin, however far down the screenplay the
/// page is, and no line of text leaves the text area of the sheet it starts on, into the gap
/// between two sheets or onto the next one.
///
/// Page simulation always gives the title page the first sheet, its six fields synthesized empty
/// when the screenplay has none, so the script opens on the second.
void _expectMarginsKept(WidgetTester tester, double zoom) {
  final layout = OcptEditorPreviewLayout(metrics: FountainLayoutMetrics.usLetter(), zoom: zoom);
  final sheetExtent = layout.pageHeight + OcptEditorPreviewLayout.pageGap;
  final sheetsTop = _firstSheetTop(tester);
  final document = SuperEditorInspector.findDocument()!;
  final documentLayout = SuperEditorInspector.findDocumentLayout();

  final bodyNodes = [
    for (final node in document)
      if (node is ParagraphNode && !OcptWysiwygCodec.isTitlePageNode(node)) node,
  ];
  // The body node opening each script page, the first body node included.
  final pageOpeners = [
    for (final node in bodyNodes)
      if ((node.getMetadataValue(ocptStartsNewPageMetadataKey) as double? ?? 0) != 0) node,
  ];
  expect(pageOpeners.first, bodyNodes.first);
  expect(pageOpeners.length, greaterThan(8), reason: "zoom $zoom: too short to show a drift");

  for (var index = 0; index < pageOpeners.length; index++) {
    final sheet = index + 1;
    final textTop = _textExtentOf(documentLayout, pageOpeners[index]).top;
    expect(
      textTop - (sheetsTop + sheet * sheetExtent),
      closeTo(layout.marginTop, _tolerance),
      reason: "zoom $zoom: the first line of sheet ${sheet + 1} is off its top margin",
    );
  }

  for (final node in bodyNodes) {
    final extent = _textExtentOf(documentLayout, node);
    final sheet = ((extent.top - sheetsTop + _tolerance) / sheetExtent).floor();
    final sheetTop = sheetsTop + sheet * sheetExtent;
    expect(
      extent.top,
      greaterThanOrEqualTo(sheetTop + layout.marginTop - _tolerance),
      reason:
          "zoom $zoom: [${node.text.toPlainText()}] starts in the top margin of sheet "
          "${sheet + 1}",
    );
    expect(
      extent.bottom,
      lessThanOrEqualTo(sheetTop + layout.pageHeight),
      reason:
          "zoom $zoom: [${node.text.toPlainText()}] runs off the bottom of sheet "
          "${sheet + 1}",
    );
  }
}

/// Run the tests of the margins of the styled editor's simulated pages.
void main() {
  // A blinking caret schedules a repeating `Timer` for as long as the editor has a selection.
  BlinkController.indeterminateAnimationsEnabled = false;

  setUpAll(_loadCourierPrime);

  test("the text engine renders a line at its rounded height, which the layout reports", () {
    // The premise of the pagination: a line set `lineHeight` tall renders a whole number of pixels
    // tall, and `renderedLineHeight` says which. 110 % is a zoom where the two differ.
    final layout = OcptEditorPreviewLayout(metrics: FountainLayoutMetrics.usLetter(), zoom: 1.1);

    expect(layout.lineHeight, isNot(closeTo(layout.lineHeight.roundToDouble(), 0.1)));
    expect(layout.renderedLineHeight, layout.lineHeight.roundToDouble());
  });

  group("every page keeps its margins, down to the last one", () {
    for (final zoom in _zooms) {
      testWidgets("at ${(zoom * 100).round()} %, with a title page", (tester) async {
        await _pumpPage(tester, "$_titlePage$_body", zoom);

        _expectMarginsKept(tester, zoom);
      });

      testWidgets("at ${(zoom * 100).round()} %, with an empty title page", (tester) async {
        await _pumpPage(tester, _body, zoom);

        _expectMarginsKept(tester, zoom);
      });
    }
  });
}
