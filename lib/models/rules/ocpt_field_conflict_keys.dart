// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_kind.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';

/// Get the objects a person needs the place of to read [conflicts]: the object of each conflict
/// and every object one of its values names, as `(table, row)` pairs.
Set<(String, String)> ocptFieldConflictPlaceKeys(OcptFieldConflicts conflicts) {
  final keys = <(String, String)>{};
  for (final conflict in [...conflicts.conflicts, ...conflicts.journal]) {
    keys.add((conflict.tableName, conflict.rowId));
    void addReference(String column, Object? value) {
      final spec = ocptFieldValueSpecOf(conflict.tableName, column);
      if (spec.kind == OcptFieldValueKind.reference && value is String && value.isNotEmpty) {
        keys.add((spec.referencedTable!, value));
      }
    }

    if (conflict.columnName.isNotEmpty) {
      addReference(conflict.columnName, conflict.winnerValue);
      addReference(conflict.columnName, conflict.loserValue);
      addReference(conflict.columnName, conflict.currentValue);
      for (final decision in conflict.decisions) {
        addReference(conflict.columnName, ocptDecodeFieldValue(decision.outcomeText));
        addReference(conflict.columnName, ocptDecodeFieldValue(decision.discardedText));
      }
    }
    for (final entry in conflict.editedValues.entries) {
      addReference(entry.key, entry.value);
    }
  }

  return keys;
}
