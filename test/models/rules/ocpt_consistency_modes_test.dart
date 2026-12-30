// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_modes.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// Run the tests of the modes the rules of consistency are about.
void main() {
  test(
    'the alerts are offered in the resources, the budget and the production, and nowhere else',
    () {
      expect(ocptConsistencyModes(), {
        OcptWorkspaceMode.resources,
        OcptWorkspaceMode.budget,
        OcptWorkspaceMode.production,
      });
      expect(ocptModeHasConsistencyAlerts(OcptWorkspaceMode.resources), isTrue);
      for (final mode in [
        OcptWorkspaceMode.screenplay,
        OcptWorkspaceMode.breakdown,
        OcptWorkspaceMode.shotList,
        OcptWorkspaceMode.schedule,
      ]) {
        expect(ocptModeHasConsistencyAlerts(mode), isFalse, reason: '$mode');
      }
    },
  );

  test('every rule names tables that a mode edits, so that its tab appears by itself', () {
    for (final rule in OcptConsistencyRule.values) {
      final tables = ocptConsistencyRuleTables(rule);

      expect(tables, isNotEmpty, reason: '$rule');
      for (final table in tables) {
        expect(ocptConflictModeOfTable(table), isNotNull, reason: '$rule $table');
      }
    }
  });
}
