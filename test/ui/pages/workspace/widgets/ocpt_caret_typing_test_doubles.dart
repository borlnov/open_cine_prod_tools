// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What a mode gives the caret scenarios to run them against one of its long text fields.
class CaretTypingHooks {
  /// The finder of the text field under test.
  final Finder Function() field;

  /// Write a text into the column of the field as another device would have, stamped by it, and
  /// have the mode read the project again.
  final Future<void> Function(String text) peerWrites;

  /// Write what the mode holds unsaved, as a decision or a sync would ask it to.
  final Future<void> Function() flush;

  /// Read the text the project stores in the column of the field.
  final Future<String> Function() stored;

  /// Count the open conflicts about the column of the field.
  final Future<int> Function() openConflicts;

  /// Let the frames the mode needs to react settle.
  final Future<void> Function() settle;

  /// Class constructor
  const CaretTypingHooks({
    required this.field,
    required this.peerWrites,
    required this.flush,
    required this.stored,
    required this.openConflicts,
    required this.settle,
  });
}

/// Get the controller of the text field [field].
TextEditingController caretControllerOf(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller!;

/// Focus [field] and have its keyboard report [text] with the caret at [caret], as a person typing
/// there would.
Future<void> typeAtCaret(WidgetTester tester, Finder field, String text, int caret) async {
  await tester.showKeyboard(field);
  tester.testTextInput.updateEditingValue(
    TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: caret),
    ),
  );
  await tester.pump();
}

/// Check that a text another device wrote while nobody was typing is shown without moving the
/// caret, and that what is typed afterwards is kept: no keystroke is lost, the caret stays where
/// the person had it, the field shows what the project stores and nothing is told as a conflict.
Future<void> expectConflictFreeTyping(WidgetTester tester, CaretTypingHooks hooks) async {
  await hooks.peerWrites('hello world');
  await hooks.settle();
  final field = hooks.field();
  expect(caretControllerOf(tester, field).text, 'hello world');

  // The caret is put after "hello": the person is about to type there.
  await typeAtCaret(tester, field, 'hello world', 5);
  expect(caretControllerOf(tester, field).selection.baseOffset, 5);

  await hooks.peerWrites('hello brave world');
  await hooks.settle();
  final adopted = caretControllerOf(tester, hooks.field());
  expect(adopted.text, 'hello brave world');
  expect(adopted.selection.baseOffset, 5, reason: 'the caret stays where the person had it');

  await typeAtCaret(tester, hooks.field(), 'helloX brave world', 6);
  await hooks.settle();
  expect(caretControllerOf(tester, hooks.field()).text, 'helloX brave world');
  expect(caretControllerOf(tester, hooks.field()).selection.baseOffset, 6);

  await hooks.flush();
  await hooks.settle();
  expect(await hooks.stored(), 'helloX brave world');
  expect(caretControllerOf(tester, hooks.field()).text, 'helloX brave world');
  expect(await hooks.openConflicts(), 0);
}

/// Check that a text another device wrote while a person had typed on is not shown over what they
/// typed: no keystroke is lost, the caret stays where it was, the field shows what is stored once
/// it is written, and the other text is kept as a conflict.
Future<void> expectConflictingTyping(WidgetTester tester, CaretTypingHooks hooks) async {
  await hooks.peerWrites('abc');
  await hooks.settle();

  await typeAtCaret(tester, hooks.field(), 'abcX', 4);
  await hooks.settle();
  expect(caretControllerOf(tester, hooks.field()).text, 'abcX');

  // The other device's text arrives while the typed one is still pending.
  await hooks.peerWrites('abc from the peer');
  await hooks.settle();
  final typed = caretControllerOf(tester, hooks.field());
  expect(typed.text, 'abcX', reason: 'what was typed is not replaced');
  expect(typed.selection.baseOffset, 4);

  await typeAtCaret(tester, hooks.field(), 'abcXY', 5);
  await hooks.settle();
  expect(caretControllerOf(tester, hooks.field()).text, 'abcXY');
  expect(caretControllerOf(tester, hooks.field()).selection.baseOffset, 5);

  await hooks.flush();
  await hooks.settle();
  expect(await hooks.stored(), 'abcXY');
  expect(caretControllerOf(tester, hooks.field()).text, 'abcXY');
  expect(await hooks.openConflicts(), 1);
}
