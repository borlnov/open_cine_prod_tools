// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_styled_jump_handler.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/super_editor/ocpt_wysiwyg_codec.dart';
import 'package:super_editor/super_editor.dart';

/// Run the tests of the line the caret is reported on.
void main() {
  /// The full text: a two-line title page and its blank line, then two body lines.
  const text = 'Title: X\nAuthor: Y\n\nINT. A - DAY\n\nHe runs.';

  OcptStyledJumpHandler handlerOver(MutableDocument document, {required bool hasTitlePage}) =>
      OcptStyledJumpHandler(
        documentOf: () => document,
        composerOf: () => throw UnimplementedError(),
        editorOf: () => throw UnimplementedError(),
        mappingOf: () => OcptWysiwygLineMapping.build(
          sourceText: 'INT. A - DAY\n\nHe runs.',
          blankLinesBeforeByNode: const [0, 1],
          trailingBlankLines: 0,
        ),
        titlePageNodeCountOf: () => hasTitlePage ? 1 : 0,
        titlePagePrefixLengthOf: () => hasTitlePage ? 'Title: X\nAuthor: Y\n\n'.length : 0,
        documentLayoutKey: GlobalKey(),
        focusNode: FocusNode(),
        isMounted: () => true,
      );

  MutableDocument documentOf(int count) => MutableDocument(
    nodes: [
      for (var i = 0; i < count; i++) ParagraphNode(id: 'n$i', text: AttributedText('line $i')),
    ],
  );

  test('a body line is reported against the full text, the title page included', () {
    final handler = handlerOver(documentOf(3), hasTitlePage: true);

    expect(handler.lineOfNode('n1', text), 3);
    expect(handler.lineOfNode('n2', text), 5);
  });

  test('a caret in a title-page field has no body line', () {
    final handler = handlerOver(documentOf(3), hasTitlePage: true);

    expect(handler.lineOfNode('n0', text), isNull);
    expect(handler.lineOfNode(null, text), isNull);
  });

  test('without a title page the body line is the line', () {
    final handler = handlerOver(documentOf(2), hasTitlePage: false);

    expect(handler.lineOfNode('n1', 'INT. A - DAY\n\nHe runs.'), 2);
  });
}
