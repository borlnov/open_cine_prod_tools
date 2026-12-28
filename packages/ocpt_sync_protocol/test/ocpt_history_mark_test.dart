// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:test/test.dart';

/// Run the tests of [OcptHistoryMark].
void main() {
  group('OcptHistoryMark', () {
    test('goes through JSON with a string or with null', () {
      for (final mark in ['abc', null, 'x' * OcptHistoryMark.maxLength]) {
        final original = OcptHistoryMark(mark);

        expect(OcptHistoryMark.fromJson(original.toJson()), original);
      }
    });

    test('refuses a missing, mistyped or too long mark', () {
      for (final json in <Map<String, dynamic>>[
        {},
        {'mark': 1},
        {'mark': 'x' * (OcptHistoryMark.maxLength + 1)},
      ]) {
        expect(() => OcptHistoryMark.fromJson(json), throwsA(isA<OcptSyncMalformedDataError>()));
      }
    });
  });
}
