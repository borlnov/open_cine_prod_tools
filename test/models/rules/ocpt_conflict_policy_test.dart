// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';

/// Run the guard of the conflict policy: every column of every synchronised table is classified.
void main() {
  late OcptProjectDatabase database;

  setUp(() => database = OcptProjectDatabase.memory());
  tearDown(() => database.close());

  test('classifies every column of every synchronised table, exactly once', () {
    final unclassified = <String>[];
    for (final table in ocptSynchronisedTables(database)) {
      final name = table.actualTableName;
      final columns = [for (final column in table.$columns) column.name];
      for (final column in columns) {
        final hits = [
          for (final policy in OcptConflictFieldPolicy.values)
            if (ocptConflictPolicyColumns(name, policy).contains(column)) policy,
        ];
        if (hits.length != 1) {
          unclassified.add('$name.$column (${hits.length} policies)');
        }
      }
    }

    expect(unclassified, isEmpty);
  });

  test('names no table nor column that does not exist', () {
    final tables = {
      for (final table in ocptSynchronisedTables(database))
        table.actualTableName: {for (final column in table.$columns) column.name},
    };
    final stale = <String>[];
    for (final name in ocptConflictPolicyTableNames) {
      if (!tables.containsKey(name)) {
        stale.add(name);
        continue;
      }
      for (final policy in OcptConflictFieldPolicy.values) {
        for (final column in ocptConflictPolicyColumns(name, policy)) {
          if (!tables[name]!.contains(column)) {
            stale.add('$name.$column');
          }
        }
      }
    }

    expect(stale, isEmpty);
    expect(ocptConflictPolicyTableNames.toSet(), tables.keys.toSet());
  });

  test('reads the Dart spelling of a column, and ignores what it does not know', () {
    expect(ocptConflictPolicyOf('shots', 'framing'), OcptConflictFieldPolicy.longText);
    expect(ocptConflictPolicyOf('shots', 'shotSize'), OcptConflictFieldPolicy.short);
    expect(ocptConflictPolicyOf('shots', 'sortKey'), OcptConflictFieldPolicy.ignored);
    expect(ocptConflictPolicyOf('shots', 'nope'), OcptConflictFieldPolicy.ignored);
    expect(ocptConflictPolicyOf('nope', 'framing'), OcptConflictFieldPolicy.ignored);
    expect(ocptConflictPolicyOf('people', 'allergies'), OcptConflictFieldPolicy.longText);
    expect(ocptIsEditableColumn('scenes', 'heading'), isFalse);
    expect(ocptIsEditableColumn('shots', 'notes'), isTrue);
  });
}
