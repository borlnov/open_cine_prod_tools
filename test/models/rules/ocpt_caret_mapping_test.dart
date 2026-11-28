// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_caret_mapping.dart';

/// Run the tests of the mapping of a caret across a replaced text.
void main() {
  const from = 'one\ntwo\nthree';

  int map(String to, int offset) => ocptMapCaretOffset(from: from, to: to, offset: offset);

  test('a caret before the change stays where it is', () {
    expect(map('one\nTWO and more\nthree', 2), 2);
  });

  test('a caret after the change follows the change of length', () {
    expect(map('one\nTWO and more\nthree', from.length - 2), from.length - 2 + 9);
    expect(map('one\nthree', from.length - 2), 'one\nthree'.length - 2);
  });

  test('a caret inside the part that changed goes to its start', () {
    expect(map('one\nTWO and more\nthree', 5), 4);
  });

  test('the answer is always an offset of the new text', () {
    expect(map('', 5), 0);
    expect(map('one', from.length), 3);
    expect(ocptMapCaretOffset(from: from, to: from, offset: 99), from.length);
    expect(ocptMapCaretOffset(from: from, to: from, offset: -3), 0);
  });
}
