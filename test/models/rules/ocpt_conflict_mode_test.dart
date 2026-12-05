// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// Run the tests of the mapping of tables to production modes.
void main() {
  test('every synchronised table belongs to a mode or is declared modeless', () async {
    final database = OcptProjectDatabase.memory();
    addTearDown(database.close);

    final unclassified = [
      for (final table in ocptSynchronisedTables(database))
        if (ocptConflictModeOfTable(table.actualTableName) == null &&
            !ocptConflictModelessTables.contains(table.actualTableName))
          table.actualTableName,
    ];

    expect(unclassified, isEmpty);
  });

  test('a scene conflict is shown in the screenplay mode', () {
    expect(ocptConflictModeOfTable('screenplays'), OcptWorkspaceMode.screenplay);
    expect(ocptConflictModeOfTable('shots'), OcptWorkspaceMode.shotList);
    expect(ocptConflictModeOfTable('budget_lines'), OcptWorkspaceMode.budget);
    expect(ocptConflictModeOfTable('screenplay_revisions'), isNull);
  });

  test('a document is shown where what it belongs to is shown', () {
    expect(ocptConflictModeOfRow('assets', {'kind': 'receipt'}), OcptWorkspaceMode.budget);
    expect(
      ocptConflictModeOfRow('assets', {'kind': 'storyboardPanelImage'}),
      OcptWorkspaceMode.shotList,
    );
    expect(
      ocptConflictModeOfRow('assets', {'kind': 'floorPlanUnderlay'}),
      OcptWorkspaceMode.shotList,
    );
    expect(ocptConflictModeOfRow('assets', {'kind': 'personPhoto'}), OcptWorkspaceMode.resources);
    expect(ocptConflictModeOfRow('assets', null), OcptWorkspaceMode.resources);
    expect(ocptConflictModeOfRow('shots', null), OcptWorkspaceMode.shotList);
  });
}
