// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_field_labels.dart';

/// Run the tests of the words the conflicts name fields and objects by.
void main() {
  for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
    group('in $locale', () {
      late Tr tr;

      setUp(() async {
        tr = await Tr.load(locale);
      });

      test('every long and short column of the policy has a label', () {
        for (final table in ocptConflictPolicyTableNames) {
          for (final policy in [OcptConflictFieldPolicy.longText, OcptConflictFieldPolicy.short]) {
            for (final column in ocptConflictPolicyColumns(table, policy)) {
              final label = ocptConflictFieldLabel(tr, table, ocptDartFieldName(column));
              expect(label, isNotNull, reason: '$table.$column');
              expect(label, isNotEmpty, reason: '$table.$column');
            }
          }
        }
      });

      test('every table of the policy has the word for one of its objects', () {
        for (final table in ocptConflictPolicyTableNames) {
          expect(ocptConflictObjectKindLabel(tr, table), isNotEmpty, reason: table);
        }
      });

      test('an ignored column has no label', () {
        expect(ocptConflictFieldLabel(tr, 'shots', 'sortKey'), isNull);
      });
    });
  }

  test('in French a scene is a sequence', () async {
    final tr = await Tr.load(const Locale('fr'));

    expect(ocptConflictObjectKindLabel(tr, 'scenes'), 'Séquence');
  });
}
