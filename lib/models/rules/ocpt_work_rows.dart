// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The key under which the conflict about a deleted row lists the rows another person created or
/// changed inside it, among the values it records: it names no column, so a restore writes nothing
/// for it.
const ocptWorkValuesKey = '@work';

/// Get the text that lists [rows] (`table/id` each): one per line, sorted, the same on every
/// replica for the same rows.
String ocptWorkRowsText(Iterable<String> rows) => (rows.toList()..sort()).join('\n');

/// Get the rows [value] (what a conflict recorded under [ocptWorkValuesKey]) lists, as `table/id`,
/// none for a value that is not a text.
List<String> ocptWorkRowsOf(Object? value) =>
    value is String && value.isNotEmpty ? value.split('\n') : const [];
