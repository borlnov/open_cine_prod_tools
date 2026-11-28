// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_line_delta.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';

void main() {
  const texts = [
    '',
    'a',
    'a\nb\nc',
    'a\nb\nc\n',
    'a\nX\nc',
    'X\na\nb\nc',
    'a\nc',
    'a\nb\nb\nc\nd\ne\nf',
    'a\nB\nb\nc\nZ\ne\nf\nG',
    'completely\ndifferent',
  ];

  group('a delta between two texts', () {
    for (final from in texts) {
      for (final to in texts) {
        test('applies forwards and inverts: ${from.length} -> ${to.length}', () {
          final delta = ocptComputeLineDelta(from, to);

          expect(delta.applyTo(from), to);
          expect(delta.invert().applyTo(to), from);
        });
      }
    }

    test('is empty for equal texts', () {
      expect(ocptComputeLineDelta('a\nb', 'a\nb').isEmpty, isTrue);
    });

    test('only holds the changed region of a long text', () {
      final from = [for (var i = 0; i < 500; i++) 'line $i'].join('\n');
      final to = from.replaceFirst('line 250\n', 'changed\n');

      final delta = ocptComputeLineDelta(from, to);

      expect(delta.hunks, hasLength(1));
      expect(delta.hunks.single.removed, ['line 250']);
      expect(delta.hunks.single.added, ['changed']);
    });

    test('survives its encoding', () {
      final delta = ocptComputeLineDelta('a\nb\nc', 'a\nX\nY\nc\nd');

      expect(OcptLineDelta.decode(delta.encode()), delta);
    });

    test('refuses a text it was not computed against', () {
      final delta = ocptComputeLineDelta('a\nb\nc', 'a\nX\nc');

      expect(delta.applyTo('a\nother\nc'), isNull);
      expect(delta.applyTo('a'), isNull);
    });

    test('refuses an encoding that is not a delta', () {
      expect(() => OcptLineDelta.decode('{"v":2,"h":[]}'), throwsFormatException);
      expect(() => OcptLineDelta.decode('not json'), throwsFormatException);
    });
  });

  group('the identifiers of revisions', () {
    test('a merge has the same id whichever side names its parents first', () {
      expect(ocptMergeRevisionId('x', 'y'), ocptMergeRevisionId('y', 'x'));
      expect(ocptMergeRevisionId('x', 'y'), isNot(ocptMergeRevisionId('x', 'z')));
    });

    test('two replicas holding one text derive one root', () {
      final digest = ocptTextDigest('a\nb');

      expect(
        ocptRootRevisionId(screenplayId: 's', textDigest: digest),
        ocptRootRevisionId(screenplayId: 's', textDigest: ocptTextDigest('a\nb')),
      );
      expect(
        ocptRootRevisionId(screenplayId: 's', textDigest: digest),
        isNot(ocptRootRevisionId(screenplayId: 's', textDigest: ocptTextDigest('a\nc'))),
      );
    });

    test('a hunk of a merge has a stable conflict id', () {
      expect(
        ocptHunkConflictId(revisionId: 'm', hunkIndex: 1),
        ocptHunkConflictId(revisionId: 'm', hunkIndex: 1),
      );
      expect(
        ocptHunkConflictId(revisionId: 'm', hunkIndex: 1),
        isNot(ocptHunkConflictId(revisionId: 'm', hunkIndex: 2)),
      );
    });
  });
}
