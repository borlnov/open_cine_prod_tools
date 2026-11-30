// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';

/// Run the tests of the deterministic id of a link row.
void main() {
  test('the same table and parents mint the same id', () {
    expect(
      ocptDeterministicLinkId(tableName: 'scene_sets', parentIds: ['a', 'b']),
      ocptDeterministicLinkId(tableName: 'scene_sets', parentIds: ['a', 'b']),
    );
  });

  test('another table, another parent or another order mints another id', () {
    final base = ocptDeterministicLinkId(tableName: 'scene_sets', parentIds: ['a', 'b']);

    expect(
      ocptDeterministicLinkId(tableName: 'scene_elements', parentIds: ['a', 'b']),
      isNot(base),
    );
    expect(ocptDeterministicLinkId(tableName: 'scene_sets', parentIds: ['a', 'c']), isNot(base));
    expect(ocptDeterministicLinkId(tableName: 'scene_sets', parentIds: ['b', 'a']), isNot(base));
  });
}
