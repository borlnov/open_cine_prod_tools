// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_three_way_merge.dart';

/// Run the tests of the three way merge.
void main() {
  String clean(OcptThreeWayMergeResult result) {
    expect(result, isA<OcptCleanThreeWayMerge>());
    return (result as OcptCleanThreeWayMerge).mergedText;
  }

  test('identical inputs merge cleanly back to the same text', () {
    const text = 'INT. HOUSE - DAY\n\nAction.\n';

    final result = ocptThreeWayMerge(base: text, left: text, right: text);

    expect(clean(result), text);
  });

  test('a left-only change merges cleanly, keeping the right side untouched', () {
    const base = 'a\nb\nc';
    const left = 'a\nX\nc';
    const right = 'a\nb\nc';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nX\nc');
  });

  test('a right-only change merges cleanly, keeping the left side untouched', () {
    const base = 'a\nb\nc';
    const left = 'a\nb\nc';
    const right = 'a\nY\nc';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nY\nc');
  });

  test('non-overlapping changes on both sides combine cleanly', () {
    const base = 'a\nb\nc\nd\ne';
    const left = 'a\nX\nc\nd\ne';
    const right = 'a\nb\nc\nY\ne';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nX\nc\nY\ne');
  });

  test('the same region changed differently on both sides is a conflict', () {
    const base = 'a\nb\nc';
    const left = 'a\nX\nc';
    const right = 'a\nY\nc';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(result, isA<OcptThreeWayMergeConflict>());
    final conflict = result as OcptThreeWayMergeConflict;
    expect(conflict.hunks, hasLength(1));
    expect(conflict.hunks.single.baseLines, ['b']);
    expect(conflict.hunks.single.leftLines, ['X']);
    expect(conflict.hunks.single.rightLines, ['Y']);
  });

  test('both sides making the exact same edit is clean, not a conflict', () {
    const base = 'a\nb\nc';
    const left = 'a\nX\nc';
    const right = 'a\nX\nc';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nX\nc');
  });

  test('an insertion on one side merges cleanly', () {
    const base = 'a\nb';
    const left = 'a\nX\nb';
    const right = 'a\nb';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nX\nb');
  });

  test('insertions at the end on both sides combine cleanly', () {
    const base = 'a\nb';
    const left = 'a\nb\nX';
    const right = 'a\nb\nY';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(result, isA<OcptThreeWayMergeConflict>());
    final conflict = result as OcptThreeWayMergeConflict;
    expect(conflict.hunks.single.baseLines, isEmpty);
    expect(conflict.hunks.single.leftLines, ['X']);
    expect(conflict.hunks.single.rightLines, ['Y']);
  });

  test('a deletion on one side merges cleanly', () {
    const base = 'a\nb\nc';
    const left = 'a\nc';
    const right = 'a\nb\nc';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nc');
  });

  test('a deletion on one side and an unrelated change on the other combine cleanly', () {
    const base = 'a\nb\nc\nd';
    const left = 'a\nc\nd';
    const right = 'a\nb\nc\nY';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nc\nY');
  });

  test('a trailing newline round-trips through a clean merge', () {
    const base = 'a\nb\n';
    const left = 'a\nX\n';
    const right = 'a\nb\n';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(clean(result), 'a\nX\n');
  });

  test('a whole-document rewrite on both sides, differently, is a conflict', () {
    const base = 'a\nb';
    const left = 'X\nY';
    const right = 'P\nQ';

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(result, isA<OcptThreeWayMergeConflict>());
  });

  group('a conflict keeps every clean region of both sides', () {
    const base = 'a\nb\nc\nd\ne\nf\ng\nh';
    const left = 'a\nL1\nc\nd\ne\nf\nL2\nh';
    const right = 'a\nR1\nc\nd\nR3\nf\ng\nh';

    OcptThreeWayMergeConflict conflictOf(String left, String right) =>
        ocptThreeWayMerge(base: base, left: left, right: right) as OcptThreeWayMergeConflict;

    test('the left side kept in each overlap, the other changes still applied', () {
      final resolved = conflictOf(left, right).resolve(leftWins: true);

      expect(resolved.text, 'a\nL1\nc\nd\nR3\nf\nL2\nh');
      expect(resolved.hunks, hasLength(1));
    });

    test('the right side kept in each overlap', () {
      // `b` is changed by both sides, `e` by the right one only, `g` by the left one only.
      final resolved = conflictOf(left, right).resolve(leftWins: false);

      expect(resolved.text, 'a\nR1\nc\nd\nR3\nf\nL2\nh');
    });

    test('swapping the sides swaps the hunks and nothing else', () {
      final one = conflictOf(left, right);
      final other = conflictOf(right, left);

      expect(other.resolve(leftWins: false).text, one.resolve(leftWins: true).text);
      expect(other.hunks.single.leftLines, one.hunks.single.rightLines);
      expect(other.hunks.single.rightLines, one.hunks.single.leftLines);
    });

    test('a resolved hunk names where it landed and its context', () {
      final resolved = conflictOf(left, right).resolve(leftWins: true);

      expect(resolved.hunks.single.startLine, 1);
      expect(resolved.hunks.single.contextBefore, ['a']);
      expect(resolved.hunks.single.contextAfter, ['c', 'd', 'R3']);
    });
  });

  test('an edit in the middle of a long text merges like one in a short text', () {
    final base = [for (var i = 0; i < 3000; i++) 'line $i'].join('\n');
    final left = base.replaceFirst('line 1000\n', 'left 1000\n');
    final right = base.replaceFirst('line 2000\n', 'right 2000\n');

    final result = ocptThreeWayMerge(base: base, left: left, right: right);

    expect(
      clean(result),
      base.replaceFirst('line 1000\n', 'left 1000\n').replaceFirst('line 2000\n', 'right 2000\n'),
    );
  });
}
