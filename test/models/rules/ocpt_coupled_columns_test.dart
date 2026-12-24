// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_coupled_columns.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// Run the tests of the table of the columns that only mean something together.
void main() {
  test('every coupled column is one the conflict policy reads as an edit', () {
    for (final MapEntry(key: table, value: groups) in ocptCoupledColumns.entries) {
      for (final group in groups) {
        expect(group.length, greaterThan(1), reason: '$table: a group is two columns at least');
        for (final column in group) {
          expect(
            ocptIsEditableColumn(table, ocptDartFieldName(column)),
            isTrue,
            reason: '$table.$column is not an edited column',
          );
        }
      }
    }
  });

  test('a column is in one group of its table at most', () {
    for (final MapEntry(key: table, value: groups) in ocptCoupledColumns.entries) {
      final all = [for (final group in groups) ...group];
      expect(all.toSet().length, all.length, reason: table);
    }
  });

  test('the columns coupled with one include itself and are spelt as a stamp spells them', () {
    expect(ocptCoupledColumnsOf('budget_entries', 'debitCents'), {'debitCents', 'creditCents'});
    expect(ocptCoupledColumnsOf('budget_entries', 'label'), isEmpty);
    expect(ocptCoupledColumnsOf('unknown', 'label'), isEmpty);
  });

  test('the day and the hour an element goes back are taken back together', () {
    expect(ocptCoupledColumnsOf('elements', 'returnDate'), {'returnDate', 'returnMinute'});
    expect(ocptCoupledColumnsOf('elements', 'returnMinute'), {'returnDate', 'returnMinute'});
    expect(ocptCoupledColumnsOf('elements', 'isReturned'), isEmpty);
  });
}
