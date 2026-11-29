// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_version_coverage.dart';

/// Run the tests of the version coverage and of the typed value encoding.
void main() {
  group('coverage', () {
    test('knows only the ranges it applied, leaving a hole where one waits', () {
      final coverage = OcptVersionCoverage.empty.add(from: 0, to: 10).add(from: 25, to: 40);

      expect(coverage.prefix, 10);
      expect(coverage.extraRanges, [(25, 40)]);
      expect(coverage.contains(10), isTrue);
      expect(coverage.contains(11), isFalse);
      expect(coverage.contains(25), isFalse);
      expect(coverage.contains(26), isTrue);
      expect(coverage.contains(40), isTrue);
      expect(coverage.contains(41), isFalse);
    });

    test('closes the hole once the changeset in between is applied', () {
      final coverage = OcptVersionCoverage.empty
          .add(from: 0, to: 10)
          .add(from: 25, to: 40)
          .add(from: 10, to: 25);

      expect(coverage.prefix, 40);
      expect(coverage.extraRanges, isEmpty);
    });

    test('merges overlapping ranges from two relays, and ignores an empty one', () {
      final coverage = OcptVersionCoverage.empty
          .add(from: 0, to: 30)
          .add(from: 0, to: 50)
          .add(from: 7, to: 7);

      expect(coverage.toJson(), [
        [0, 50],
      ]);
      expect(coverage.highest, 50);
    });

    test('keeps a one-version range of a changeset that does not say where it starts', () {
      final coverage = OcptVersionCoverage.empty.add(from: 41, to: 42);

      expect(coverage.contains(42), isTrue);
      expect(coverage.contains(41), isFalse);
      expect(coverage.prefix, 0);
    });

    test('survives its stored and its JSON forms', () {
      final coverage = OcptVersionCoverage.empty
          .add(from: 0, to: 10)
          .add(from: 25, to: 40)
          .add(from: 50, to: 51);

      expect(
        OcptVersionCoverage.parse(prefix: coverage.prefix, ranges: coverage.encodedRanges),
        coverage,
      );
      expect(OcptVersionCoverage.fromJson(coverage.toJson()), coverage);
      expect(OcptVersionCoverage.parse(prefix: 0, ranges: 'junk,1:x'), OcptVersionCoverage.empty);
    });
  });

  group('typed values', () {
    test('come back as what they were', () {
      for (final value in <Object?>[null, 1, 1.5, 'a "b"\n', '', '2026-01-01T00:00:00.000Z']) {
        expect(ocptDecodeFieldValue(ocptEncodeFieldValue(value)), value);
      }
      expect(ocptDecodeFieldValue(ocptEncodeFieldValue('1')), '1');
      expect(ocptEncodeFieldValue('1'), isNot(ocptEncodeFieldValue(1)));
    });

    test('hold a blob and a map of columns', () {
      final bytes = ocptDecodeFieldValue(ocptEncodeFieldValue(Uint8List.fromList([1, 2, 3])));

      expect(bytes, Uint8List.fromList([1, 2, 3]));
      expect(ocptDecodeFieldValues(ocptEncodeFieldValues({'b': 1, 'a': 'x', 'c': null})), {
        'a': 'x',
        'b': 1,
        'c': null,
      });
    });

    test('compares a boolean with the integer SQLite stores it as', () {
      expect(ocptSameFieldValue(true, 1), isTrue);
      expect(ocptSameFieldValue(0, false), isTrue);
      expect(ocptSameFieldValue('1', 1), isFalse);
      expect(ocptSameFieldValue(null, ''), isFalse);
    });
  });
}
