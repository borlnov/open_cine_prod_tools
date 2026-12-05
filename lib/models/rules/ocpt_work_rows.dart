// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The key under which the conflict about a deleted row lists the rows another person created or
/// changed inside it, among the values it records: it names no column, so a restore writes nothing
/// for it.
const ocptWorkValuesKey = '@work';

/// How many of the rows of the work done inside a deleted row a card lists by their places: the
/// others are counted and left out.
const ocptWorkPlacesShown = 20;

/// Get how many rows [rows] (`table/id` each) hold for each table, in the order of the tables'
/// names.
Map<String, int> ocptWorkCountsByTable(Iterable<String> rows) {
  final counts = <String, int>{};
  for (final row in rows) {
    final separator = row.indexOf('/');
    if (separator > 0) {
      counts.update(row.substring(0, separator), (count) => count + 1, ifAbsent: () => 1);
    }
  }

  return Map.fromEntries(counts.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
}

/// Get the text that lists [rows] (`table/id` each): one per line, sorted, the same on every
/// replica for the same rows.
String ocptWorkRowsText(Iterable<String> rows) => (rows.toList()..sort()).join('\n');

/// Get the rows [value] (what a conflict recorded under [ocptWorkValuesKey]) lists, as `table/id`,
/// none for a value that is not a text.
List<String> ocptWorkRowsOf(Object? value) =>
    value is String && value.isNotEmpty ? value.split('\n') : const [];
