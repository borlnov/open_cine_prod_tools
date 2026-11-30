// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_first_row_per_key.dart';

/// Run the tests of the read that lists a pair once.
void main() {
  List<(String, String)> keep(List<(String, String)> rows) =>
      ocptFirstRowPerKey(rows, key: (row) => row.$1, id: (row) => row.$2);

  test('rows of distinct keys are all kept, in order', () {
    expect(keep([('a', '2'), ('b', '1')]), [('a', '2'), ('b', '1')]);
  });

  test('twins keep the lowest id, whatever the order they come in', () {
    expect(keep([('a', '9'), ('b', '5'), ('a', '3')]), [('b', '5'), ('a', '3')]);
    expect(keep([('a', '3'), ('b', '5'), ('a', '9')]), [('a', '3'), ('b', '5')]);
  });
}
