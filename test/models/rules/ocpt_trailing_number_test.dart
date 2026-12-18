// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';

/// Run the tests of the trailing number rules.
void main() {
  group('ocptShiftTrailingNumber', () {
    test('keeps the letters and the zeros in front of the number', () {
      expect(ocptIncrementTrailingNumber('C012'), 'C013');
      expect(ocptIncrementTrailingNumber('C009'), 'C010');
      expect(ocptShiftTrailingNumber('A003', 2), 'A005');
    });

    test('widens a number that outgrows its zeros and never goes under zero', () {
      expect(ocptIncrementTrailingNumber('C999'), 'C1000');
      expect(ocptShiftTrailingNumber('C002', -5), 'C000');
    });

    test('leaves a text with no number untouched', () {
      expect(ocptIncrementTrailingNumber('slate'), 'slate');
      expect(ocptTrailingNumberOf('slate'), isNull);
    });
  });

  group('ocptTrailingNumberOffset', () {
    test('tells how far a number moved', () {
      expect(ocptTrailingNumberOffset(from: 'C012', to: 'C020'), 8);
      expect(ocptTrailingNumberOffset(from: 'C012', to: 'C010'), -2);
    });

    test('has no answer when a side ends with no number', () {
      expect(ocptTrailingNumberOffset(from: 'C012', to: 'x'), isNull);
    });
  });
}
