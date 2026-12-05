// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deleted_row_restore.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_scene_naming_tables.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_work_rows.dart';

/// Run the tests of the small rules the conflicts about work inside a deleted row read.
void main() {
  test('the rows of the work are listed sorted, and read back', () {
    final text = ocptWorkRowsText(['shots/b', 'people/a']);

    expect(text, 'people/a\nshots/b');
    expect(ocptWorkRowsOf(text), ['people/a', 'shots/b']);
  });

  test('the work is counted by table, in the order of the names, whatever the rows', () {
    expect(ocptWorkCountsByTable(['shots/b', 'sets/a', 'shots/c', 'broken']), {
      'sets': 1,
      'shots': 2,
    });
    expect(ocptWorkCountsByTable(const []), isEmpty);
  });

  test('a value that is no text lists no row', () {
    expect(ocptWorkRowsOf(null), isEmpty);
    expect(ocptWorkRowsOf(''), isEmpty);
    expect(ocptWorkRowsOf(3), isEmpty);
  });

  test('everything can be restored but a scene', () {
    expect(ocptCanRestoreDeletedRow('scenes'), isFalse);
    expect(ocptCanRestoreDeletedRow('people'), isTrue);
    expect(ocptCanRestoreDeletedRow('shots'), isTrue);
  });

  test('the tables naming a scene are every synchronised table with a scene id column', () async {
    final database = OcptProjectDatabase.memory();
    addTearDown(database.close);
    final carriers = <String>{
      for (final table in database.allTables)
        if (table.$columns.any((column) => column.name == 'scene_id')) table.actualTableName,
    };

    expect(ocptSceneNamingTables.difference({'scenes'}), carriers);
  });
}
