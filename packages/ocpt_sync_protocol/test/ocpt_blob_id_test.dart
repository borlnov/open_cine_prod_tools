// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:test/test.dart';

/// Run the tests of [OcptBlobId].
void main() {
  group('OcptBlobId', () {
    final valid = 'ab12' * 16;

    test('accepts 64 lowercase hex digits', () {
      expect(OcptBlobId.isValid(valid), isTrue);
      expect(OcptBlobId.require(valid), valid);
    });

    test('refuses a wrong length, an uppercase digit, a non-hex character and a stray newline', () {
      expect(OcptBlobId.isValid(valid.substring(1)), isFalse);
      expect(OcptBlobId.isValid('${valid}0'), isFalse);
      expect(OcptBlobId.isValid(valid.toUpperCase()), isFalse);
      expect(OcptBlobId.isValid('g${valid.substring(1)}'), isFalse);
      expect(OcptBlobId.isValid('$valid\n'), isFalse);
      expect(OcptBlobId.isValid(''), isFalse);
    });

    test('require throws a FormatException on a malformed id', () {
      expect(() => OcptBlobId.require('nope'), throwsFormatException);
    });
  });
}
