// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_spans.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../ui/pages/workspace/widgets/ocpt_conflicts_test_doubles.dart';

/// Run the tests of where a conflicting passage stands in the text.
void main() {
  const text = 'a\nb\nkept 1\nkept 2\nc\nd';

  test('locates the passage of an open card, lines and offsets', () {
    final group = testConflictGroup(winnerText: 'kept 1\nkept 2', loserText: 'x');
    final spans = ocptConflictSpans(
      text: text,
      screenplayId: 'screenplay-1',
      groups: [
        testConflictGroup(
          winnerText: 'kept 1\nkept 2',
          contextBefore: 'a\nb',
          contextAfter: 'c\nd',
        ),
      ],
    );

    expect(group, isNotNull);
    expect(spans.single.startLine, 2);
    expect(spans.single.lineCount, 2);
    expect(text.substring(spans.single.startOffset, spans.single.endOffset), 'kept 1\nkept 2');
  });

  test('leaves out a passage that cannot be found, a resolved card and a whole text', () {
    final spans = ocptConflictSpans(
      text: text,
      screenplayId: 'screenplay-1',
      groups: [
        testConflictGroup(id: 'lost', winnerText: 'gone'),
        testConflictGroup(
          id: 'done',
          winnerText: 'kept 1\nkept 2',
          contextBefore: 'a\nb',
          contextAfter: 'c\nd',
          isOpen: false,
        ),
        testConflictGroup(id: 'whole', kind: OcptSyncConflictKind.screenplayFullText),
      ],
    );

    expect(spans, isEmpty);
  });

  test('says whether a merge changed the line under the caret', () {
    const before = 'one\ntwo\nthree\nfour';
    const after = 'one\nTWO\nthree\nfour';

    expect(ocptChangedAroundLine(before: before, after: after, line: 1), isTrue);
    expect(ocptChangedAroundLine(before: before, after: after, line: 3), isFalse);
    expect(ocptChangedAroundLine(before: before, after: before, line: 1), isFalse);
  });
}
