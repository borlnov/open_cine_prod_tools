// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_kind.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// The labels the tests format with.
final _labels = OcptFieldValueLabels(
  empty: '—',
  yes: 'Yes',
  no: 'No',
  deletedSuffix: (_) => '(deleted)',
  unknownReference: (_) => '(unknown)',
  weekdayNames: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
  everyDay: 'Every day',
  formatDate: (date) => '${date.year}-${date.month}-${date.day}',
  formatMoney: (cents, currency) => '${(cents / 100).toStringAsFixed(2)} $currency',
  formatNumber: (value) => '$value',
  enumLabel: (table, column, raw) => raw == 'known' ? 'Known' : null,
  crewPositionLabel: (id) => id == 'director' ? 'Director' : null,
);

/// Format [value] for the column [column] (SQL name) of [table].
String _format(
  String table,
  String column,
  Object? value, {
  OcptFieldReferenceName Function(String, String)? reference,
}) => ocptFormatFieldValue(
  tableName: table,
  dartColumnName: ocptDartFieldName(column),
  value: value,
  labels: _labels,
  referenceName: reference ?? (table, id) => null,
  currencyCode: 'EUR',
);

/// Run the tests of the formatting of field values.
void main() {
  test('every short column of the policy has a way to be read', () {
    for (final table in ocptConflictPolicyTableNames) {
      expect(ocptShortColumnsWithoutValueSpec(table), isEmpty, reason: table);
    }
  });

  test('a column no spec names is read as a text', () {
    expect(ocptFieldValueSpecOf('shots', 'framing').kind, OcptFieldValueKind.text);
    expect(_format('shots', 'framing', 'Wide'), 'Wide');
  });

  test('empty and null values are shown as the empty word', () {
    expect(_format('shots', 'lens', null), '—');
    expect(_format('shots', 'lens', ''), '—');
  });

  test('numbers, money, durations and times are formatted', () {
    expect(_format('budget_lines', 'quantity_milli', 1500), '1.5');
    expect(_format('budget_lines', 'unit_amount_cents', 12345), '123.45 EUR');
    expect(_format('budget_allowances', 'unit_amount_milli_cents', 250000), '2.50 EUR');
    expect(_format('budget_lines', 'vat_rate_basis_points', 2000), '20.0 %');
    expect(_format('budget_shares', 'share_permille', 125), '12.5 %');
    expect(_format('shots', 'estimated_duration_ms', 75000), '01:15');
    expect(_format('shooting_day_events', 'minute', 870), '14:30');
    expect(_format('shooting_day_blocks', 'duration_minutes', 90), '1 h 30');
    expect(_format('people', 'commute_km_milli', 12400), '12.4 km');
  });

  test('dates, booleans and weekdays are formatted', () {
    expect(_format('shooting_days', 'date', '2026-03-04T00:00:00.000'), '2026-3-4');
    for (final zone in const ['Z', ' +14:00', ' -11:00']) {
      expect(_format('shooting_days', 'date', '2026-03-04T00:00:00.000$zone'), '2026-3-4');
    }
    expect(_format('shooting_days', 'date', 'not a date'), 'not a date');
    expect(_format('elements', 'is_secured', 1), 'Yes');
    expect(_format('elements', 'is_secured', 0), 'No');
    expect(_format('people', 'is_transport_autonomous', null), '—');
    expect(_format('location_availabilities', 'weekdays', 0x7F), 'Every day');
    expect(_format('location_availabilities', 'weekdays', 0x05), 'Mon, Wed');
  });

  test('an enumeration is worded, and an unknown name is shown as it is', () {
    expect(_format('shots', 'status', 'known'), 'Known');
    expect(_format('shots', 'status', 'fromTheFuture'), 'fromTheFuture');
    expect(_format('shooting_slot_crew', 'position_id', 'director'), 'Director');
    expect(_format('shooting_slot_crew', 'position_id', 'custom'), 'custom');
  });

  test('a reference is shown as the name of its row, deleted or unknown', () {
    expect(
      _format(
        'roles',
        'person_id',
        'p1',
        reference: (t, id) => (name: 'Antoine', isDeleted: false),
      ),
      'Antoine',
    );
    expect(
      _format('roles', 'person_id', 'p1', reference: (t, id) => (name: 'Antoine', isDeleted: true)),
      'Antoine (deleted)',
    );
    expect(_format('roles', 'person_id', 'p1'), '(unknown)');
  });

  test('a value of the wrong shape is shown as it is', () {
    expect(_format('shots', 'planned_takes', 'many'), 'many');
    expect(_format('budget_lines', 'unit_amount_cents', 'x'), 'x');
  });
}
