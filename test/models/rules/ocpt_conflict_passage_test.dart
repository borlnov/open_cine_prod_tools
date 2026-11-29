// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';

/// Run the tests of the location and replacement of a conflicting passage.
void main() {
  const text = 'a\nb\nc\nkept 1\nkept 2\nd\ne\nf';

  group('ocptLocatePassage', () {
    test('finds the passage by its text and context, the line being a hint', () {
      final span = ocptLocatePassage(
        text: text,
        passage: 'kept 1\nkept 2',
        contextBefore: 'b\nc',
        contextAfter: 'd\ne',
        hintLine: 40,
      );

      expect(span?.start, 3);
      expect(span?.length, 2);
    });

    test('answers null once the passage itself changed', () {
      expect(
        ocptLocatePassage(
          text: text.replaceFirst('kept 2', 'edited'),
          passage: 'kept 1\nkept 2',
          contextBefore: 'b\nc',
          contextAfter: 'd\ne',
          hintLine: 3,
        ),
        isNull,
      );
    });

    test('finds the passage although its neighbouring lines changed since', () {
      final span = ocptLocatePassage(
        text: text.replaceFirst('\nc\n', '\n#3# c\n').replaceFirst('\nd\n', '\nD!\n'),
        passage: 'kept 1\nkept 2',
        contextBefore: 'b\nc',
        contextAfter: 'd\ne',
        hintLine: 3,
      );

      expect(span?.start, 3);
    });

    test('does not find a short line its author rewrote when the same line sits elsewhere', () {
      const rewritten = 'x\nOui, bien sûr.\ny\nz\nk\nOui.\nw';

      expect(
        ocptLocatePassage(
          text: rewritten,
          passage: 'Oui.',
          contextBefore: 'x',
          contextAfter: 'y',
          hintLine: 1,
        ),
        isNull,
      );
    });

    test('blank lines of the context match anywhere and count for nothing', () {
      expect(
        ocptLocatePassage(
          text: 'a\n\nOui.\n\nb',
          passage: 'Oui.',
          contextBefore: 'q\n',
          contextAfter: '\nr',
          hintLine: 2,
        ),
        isNull,
      );
    });

    test('never picks between repeated lines it cannot tell apart', () {
      const twice = 'x\nOui.\ny\nz\nk\nOui.\nw';

      expect(
        ocptLocatePassage(
          text: twice,
          passage: 'Oui.',
          contextBefore: 'q',
          contextAfter: 'r',
          hintLine: 3,
        ),
        isNull,
      );
      expect(
        ocptLocatePassage(
          text: twice,
          passage: 'Oui.',
          contextBefore: 'z',
          contextAfter: 'w',
          hintLine: 0,
        )?.start,
        5,
      );
    });

    test('takes the occurrence nearest the hint when the context fits both', () {
      const twice = 'x\nsame\ny\nx\nsame\ny';

      expect(
        ocptLocatePassage(
          text: twice,
          passage: 'same',
          contextBefore: 'x',
          contextAfter: 'y',
          hintLine: 4,
        )?.start,
        4,
      );
      expect(
        ocptLocatePassage(
          text: twice,
          passage: 'same',
          contextBefore: 'x',
          contextAfter: 'y',
          hintLine: 0,
        )?.start,
        1,
      );
    });

    test('finds the place of a passage the kept side deleted', () {
      final span = ocptLocatePassage(
        text: 'a\nb\nc',
        passage: '',
        contextBefore: 'a',
        contextAfter: 'b\nc',
        hintLine: 1,
      );

      expect(span?.start, 1);
      expect(span?.length, 0);
    });
  });

  group('ocptReplacePassage', () {
    test('replaces the lines of a span', () {
      const span = OcptPassageSpan(start: 3, length: 2);

      expect(
        ocptReplacePassage(text: text, span: span, replacement: 'other'),
        'a\nb\nc\nother\nd\ne\nf',
      );
      expect(ocptReplacePassage(text: text, span: span, replacement: ''), 'a\nb\nc\nd\ne\nf');
    });

    test('inserts at a place between two lines', () {
      expect(
        ocptReplacePassage(
          text: 'a\nb',
          span: const OcptPassageSpan(start: 1, length: 0),
          replacement: 'x\ny',
        ),
        'a\nx\ny\nb',
      );
    });
  });

  group('ocptLocateGap', () {
    test('finds what stands between the lines before and the lines after', () {
      final span = ocptLocateGap(
        text: 'a\nbefore\nrewritten\nby hand\nafter\nz',
        contextBefore: 'a\nbefore',
        contextAfter: 'after\nz',
        hintLine: 2,
      );

      expect(span?.start, 2);
      expect(span?.length, 2);
    });

    test('finds nothing when the lines after only come back pages further down', () {
      String textWith(int lines) =>
          ['before', for (var i = 0; i < lines; i++) 'line $i', 'NORA', 'z'].join('\n');
      OcptPassageSpan? gapOf(String text) =>
          ocptLocateGap(text: text, contextBefore: 'before', contextAfter: 'NORA', hintLine: 1);

      expect(gapOf(textWith(ocptMaxGapLines))?.length, ocptMaxGapLines);
      expect(gapOf(textWith(ocptMaxGapLines + 1)), isNull);
    });

    test('finds an empty gap, where the passage was deleted', () {
      final span = ocptLocateGap(
        text: 'a\nbefore\nafter\nz',
        contextBefore: 'before',
        contextAfter: 'after',
        hintLine: 2,
      );

      expect(span?.length, 0);
    });

    test('finds nothing without a side, with blank sides, or when either is gone', () {
      const text = 'a\nbefore\nx\nafter\nz';

      expect(
        ocptLocateGap(text: text, contextBefore: '', contextAfter: 'after', hintLine: 0),
        isNull,
      );
      expect(ocptLocateGap(text: text, contextBefore: '', contextAfter: '', hintLine: 0), isNull);
      expect(
        ocptLocateGap(text: text, contextBefore: '\n', contextAfter: 'after', hintLine: 0),
        isNull,
      );
      expect(
        ocptLocateGap(text: text, contextBefore: 'gone', contextAfter: 'after', hintLine: 0),
        isNull,
      );
      expect(
        ocptLocateGap(text: text, contextBefore: 'before', contextAfter: 'gone', hintLine: 0),
        isNull,
      );
    });

    test('refuses two places equally near rather than guess', () {
      final span = ocptLocateGap(
        text: 'before\nx\nafter\nm\nbefore\ny\nafter',
        contextBefore: 'before',
        contextAfter: 'after',
        hintLine: 4,
      );

      expect(span?.start, 5);
      expect(
        ocptLocateGap(
          text: 'before\nx\nafter\nbefore\ny\nafter',
          contextBefore: 'before',
          contextAfter: 'after',
          hintLine: 3,
        ),
        isNotNull,
      );
      expect(
        ocptLocateGap(
          text: 'before\nx\nafter\nm\nbefore\ny\nafter',
          contextBefore: 'before',
          contextAfter: 'after',
          hintLine: 3,
        ),
        isNull,
      );
    });
  });
}
