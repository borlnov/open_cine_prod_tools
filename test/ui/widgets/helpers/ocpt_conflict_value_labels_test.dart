// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_value_labels.dart';

/// Run the tests of the words values are shown with.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    await initializeDateFormatting('en_GB');
  });

  /// Format [value] of [table].[column] in the language [locale].
  Future<String> format(
    Locale locale,
    String table,
    String column,
    Object? value, {
    String currency = 'EUR',
  }) async {
    final tr = await Tr.load(locale);

    return ocptFormatFieldValue(
      tableName: table,
      dartColumnName: ocptDartFieldName(column),
      value: value,
      labels: ocptFieldValueLabelsOf(tr, locale.toString()),
      referenceName: (table, id) => null,
      currencyCode: currency,
    );
  }

  test('enumerations are worded in both languages', () async {
    expect(await format(const Locale('en', 'GB'), 'shots', 'status', 'retake'), 'Retake');
    expect(await format(const Locale('fr'), 'shots', 'status', 'retake'), isNot('retake'));
    expect(await format(const Locale('fr'), 'budget_resources', 'status', 'agreed'), 'Convenu');
    expect(await format(const Locale('en', 'GB'), 'assets', 'kind', 'receipt'), 'Receipt');
    expect(await format(const Locale('en', 'GB'), 'shots', 'status', 'later'), 'later');
  });

  test('money carries the currency of the project', () async {
    final euros = await format(
      const Locale('en', 'GB'),
      'budget_lines',
      'unit_amount_cents',
      12345,
    );
    final dollars = await format(
      const Locale('en', 'GB'),
      'budget_lines',
      'unit_amount_cents',
      12345,
      currency: 'USD',
    );

    expect(euros, contains('123.45'));
    expect(euros, contains('€'));
    expect(dollars, contains(r'$'));
  });

  test('booleans, weekdays and crew positions are worded', () async {
    expect(await format(const Locale('fr'), 'elements', 'is_secured', 1), 'Oui');
    expect(
      await format(const Locale('fr'), 'location_availabilities', 'weekdays', 127),
      isNotEmpty,
    );
    expect(
      await format(const Locale('en', 'GB'), 'shooting_slot_crew', 'position_id', 'director'),
      'Director',
    );
  });

  test('coordinates and thousandths of a cent keep their decimals', () async {
    expect(
      await format(const Locale('en', 'GB'), 'locations', 'latitude', 48.856614),
      contains('48.856614'),
    );
    expect(
      await format(
        const Locale('en', 'GB'),
        'budget_allowances',
        'unit_amount_milli_cents',
        123456,
      ),
      contains('1.23456'),
    );
    expect(
      await format(
        const Locale('en', 'GB'),
        'budget_allowances',
        'unit_amount_milli_cents',
        150000,
      ),
      contains('1.50'),
    );
  });

  test('a missing or deleted object agrees with its kind in French', () async {
    final tr = await Tr.load(const Locale('fr'));
    final labels = ocptFieldValueLabelsOf(tr, 'fr');

    expect(labels.deletedSuffix('person_positions'), '(supprimée)');
    expect(labels.deletedSuffix('shots'), '(supprimé)');
    expect(labels.unknownReference('people'), '(inconnue)');
    expect(labels.unknownReference('locations'), '(inconnu)');
  });
}
