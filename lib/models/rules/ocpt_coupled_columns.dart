// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// The groups of columns of a table that only mean something together, by SQL table name: a
/// movement is a debit or a credit, a position is a catalogue id or a custom label, a slot is
/// anchored by an edge, a minute and the slot it is anchored to, the day and the hour an element
/// goes back are one deadline. Two replicas that write them
/// apart can leave each column with a different winner, so taking one back takes the others back
/// with it.
const Map<String, List<Set<String>>> ocptCoupledColumns = {
  'budget_entries': [
    {'debit_cents', 'credit_cents'},
  ],
  'elements': [
    {'return_date', 'return_minute'},
  ],
  'person_positions': [
    {'position_id', 'custom_label'},
  ],
  'shooting_slot_crew': [
    {'position_id', 'custom_label'},
  ],
  'shooting_slots': [
    {'anchor_edge', 'anchor_minute', 'anchor_slot_id'},
  ],
};

/// Get the names, as a stamp spells them, of the columns coupled with the column
/// [dartColumnName] (spelt as a stamp spells it) in [tableName], itself included, or an empty set
/// when it is coupled with none.
Set<String> ocptCoupledColumnsOf(String tableName, String dartColumnName) {
  for (final group in ocptCoupledColumns[tableName] ?? const <Set<String>>[]) {
    final names = {for (final column in group) ocptDartFieldName(column)};
    if (names.contains(dartColumnName)) {
      return names;
    }
  }

  return const {};
}
