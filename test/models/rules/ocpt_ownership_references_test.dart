// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_ownership_references.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';

/// Run the guard of the classification of the foreign keys.
void main() {
  test(
    'every foreign key of a synchronised table is classified once, as owner or as lookup',
    () async {
      final database = OcptProjectDatabase.memory();
      addTearDown(database.close);
      final keys = <String>{};
      for (final table in ocptSynchronisedTables(database)) {
        final list = await database
            .customSelect('PRAGMA foreign_key_list("${table.actualTableName}")')
            .get();
        for (final key in list) {
          keys.add('${table.actualTableName}.${key.read<String>('from')}');
        }
      }
      final owners = {
        for (final entry in ocptOwnershipReferences.entries)
          for (final column in entry.value) '${entry.key}.$column',
      };

      expect(owners.intersection(ocptLookupReferences), isEmpty, reason: 'in both lists');
      expect(
        keys.difference({...owners, ...ocptLookupReferences}),
        isEmpty,
        reason: 'unclassified',
      );
      expect({...owners, ...ocptLookupReferences}.difference(keys), isEmpty, reason: 'stale');
    },
  );
}
