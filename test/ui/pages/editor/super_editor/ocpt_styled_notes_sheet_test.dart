// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/ocpt_editor_search.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/ocpt_styled_editor_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_fountain_note.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_fountain_note_marker.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_screenplay_editor.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_note_card.dart';
import 'package:super_editor/super_editor.dart';
import 'package:super_editor/super_editor_test.dart';

import 'ocpt_styled_screenplay_editor_test_doubles.dart';

/// A note in the middle of an action line, and a line below it.
const String _source = "He waits [[old]] now.\n\nShe leaves.";

/// Pump the editor over [_source] on a phone, and open its note.
Future<void> _openNote(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_editor(_source, isCompact: true));
  await tester.pumpAndSettle();
  await _tapMarker(tester);
}

/// Build the editor over [text].
Widget _editor(
  String text, {
  bool isCompact = false,
  OcptStyledEditorController? styledController,
}) => testWrap(
  OcptStyledScreenplayEditor(
    text: text,
    pageSetup: const OcptPageSetup.standard(),
    isPageSimulationEnabled: false,
    isCompact: isCompact,
    styledController: styledController,
    areSceneNumbersVisible: false,
    isSpellCheckVisible: false,
    onTextChanged: (_) {},
    onCaretLineChanged: (_) {},
    jumpRequest: null,
  ),
);

/// Get the document of the editor.
Document _document() => SuperEditorInspector.findDocument()!;

/// Get the notes the document holds, in document order.
List<OcptFountainNote> _notes() => [
  for (final node in _document().whereType<ParagraphNode>())
    ...node.text.placeholders.values.whereType<OcptFountainNote>(),
];

/// Get the field of the card.
Finder _field() => find.descendant(of: find.byType(OcptNoteCard), matching: find.byType(TextField));

/// Tap the marker of the first note.
Future<void> _tapMarker(WidgetTester tester) async {
  await tester.tapAt(tester.getCenter(find.byType(OcptFountainNoteMarker).first));
  await tester.pumpAndSettle();
}

/// Run the tests of the sheet a note opens in on a phone.
void main() {
  BlinkController.indeterminateAnimationsEnabled = false;
  final sheet = find.byKey(const ValueKey('popup-sheet'));

  testWidgets('the note opens in a sheet, with the same editable card', (tester) async {
    await _openNote(tester);

    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.byType(OcptNoteCard)), findsOneWidget);
    expect(tester.widget<TextField>(_field()).focusNode!.hasFocus, isTrue);
    expect(tester.getRect(sheet).bottom, 844);
  });

  testWidgets('the text stays visible with the keyboard up', (tester) async {
    await _openNote(tester);
    await tester.enterText(_field(), List.filled(12, 'a long line of the note').join(' '));
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.getRect(sheet).bottom, 844 - 336);
    expect(tester.getRect(_field()).bottom, lessThanOrEqualTo(844 - 336));
  });

  for (final (name, close) in <(String, Future<void> Function(WidgetTester))>[
    ('a tap on the scrim', (tester) async => tester.tapAt(const Offset(10, 10))),
    (
      'a drag on the handle',
      (tester) async {
        final top = tester.getRect(find.byKey(const ValueKey('popup-sheet'))).topCenter;
        await tester.dragFrom(top + const Offset(0, 10), const Offset(0, 200));
      },
    ),
    ('the system back', (tester) async => tester.binding.handlePopRoute()),
  ]) {
    testWidgets('$name closes the sheet, keeping what was typed', (tester) async {
      await _openNote(tester);
      await tester.enterText(_field(), 'kept');
      await tester.pump();

      await close(tester);
      await tester.pumpAndSettle();

      expect(sheet, findsNothing);
      expect(_notes().single.text, 'kept');
    });
  }

  testWidgets('crossing the phone width keeps the note open and its text', (tester) async {
    await _openNote(tester);
    await tester.enterText(_field(), 'kept');
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();

    expect(sheet, findsNothing);
    expect(find.byType(OcptNoteCard), findsOneWidget);
    expect(_notes().single.text, 'kept');
    expect(tester.takeException(), isNull);
  });

  testWidgets('crossing the phone width keeps the caret where it was', (tester) async {
    await _openNote(tester);
    await tester.enterText(_field(), 'one two three');
    tester.widget<TextField>(_field()).controller!.selection = const TextSelection.collapsed(
      offset: 3,
    );
    await tester.pump();

    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(_field()).controller!.selection.baseOffset, 3);
  });

  testWidgets('a note the search selects does not open the sheet', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = OcptStyledEditorController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_editor(_source, isCompact: true, styledController: controller));
    await tester.pumpAndSettle();

    controller.updateSearch(
      query: const OcptEditorSearchQuery(query: 'old', isCaseSensitive: false, isWholeWord: false),
      currentMatchIndex: 0,
    );
    await tester.pumpAndSettle();

    expect(find.byType(OcptNoteCard), findsOneWidget);
    expect(sheet, findsNothing);
  });
}
