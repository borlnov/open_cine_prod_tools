// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Every table's own `CREATE TABLE` text, keyed by table name, read off [database]'s
/// `sqlite_master`. SQLite's own automatic indexes (`sqlite_autoindex_...`, one per `PRIMARY KEY`)
/// are excluded: they are not part of the schema anybody wrote, and neither this schema nor its v1
/// fixture declares any explicit index of its own.
Future<Map<String, String>> tableSqlByName(OcptProjectDatabase database) async {
  final rows = await database
      .customSelect(
        "SELECT name, sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%'",
      )
      .get();

  return {for (final row in rows) row.data['name'] as String: row.data['sql'] as String};
}

/// Turns [tableSql] — a table name mapped to its verbatim `CREATE TABLE` text — into a shape that
/// compares two schemas for the same columns and table constraints regardless of the order SQLite
/// happened to list them in, via [_topLevelClauses].
Map<String, Set<String>> schemaShape(Map<String, String> tableSql) => {
  for (final entry in tableSql.entries) entry.key: _topLevelClauses(entry.value),
};

/// The column and table-constraint definitions inside a `CREATE TABLE "name" (...)` statement, one
/// entry per comma-separated clause at the statement's own top level — a `CHECK (... IN (0, 1))`
/// column's inner comma is never split on, since it sits one parenthesis deeper.
Set<String> _topLevelClauses(String createTableSql) {
  final inner = createTableSql.substring(
    createTableSql.indexOf('(') + 1,
    createTableSql.lastIndexOf(')'),
  );

  final clauses = <String>{};
  var depth = 0;
  var clauseStart = 0;
  for (var i = 0; i < inner.length; i++) {
    switch (inner[i]) {
      case '(':
        depth++;
      case ')':
        depth--;
      case ',' when depth == 0:
        clauses.add(inner.substring(clauseStart, i).trim());
        clauseStart = i + 1;
    }
  }
  clauses.add(inner.substring(clauseStart).trim());

  return clauses;
}
