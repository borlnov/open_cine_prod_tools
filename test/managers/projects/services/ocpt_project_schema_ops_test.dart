// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Run the test of what the schema of a project holds, which a received file is stripped to.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  test('a project the app creates holds no trigger and no view', () async {
    // Those of a file received from somebody else are all dropped: one the app came to declare
    // would be dropped with them.
    final database = OcptProjectDatabase.memory();
    addTearDown(database.close);

    final rows = await database
        .customSelect("SELECT name FROM sqlite_master WHERE type IN ('trigger', 'view')")
        .get();

    expect(rows, isEmpty);
  });
}
