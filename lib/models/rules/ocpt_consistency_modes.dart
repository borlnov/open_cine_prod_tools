// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// Get the synchronised tables whose rows an alert of [rule] is about.
///
/// A rule is added to `OcptConsistencyRule` only together with its tables here (the switch is
/// exhaustive), which is what makes the `Alerts` tab appear in the modes that edit them.
Set<String> ocptConsistencyRuleTables(OcptConsistencyRule rule) => switch (rule) {
  OcptConsistencyRule.duplicatePerson => const {'people'},
  OcptConsistencyRule.duplicateLocation => const {'locations'},
  OcptConsistencyRule.duplicateSet => const {'sets'},
  OcptConsistencyRule.duplicateElement => const {'elements'},
  OcptConsistencyRule.duplicateRole => const {'roles'},
  OcptConsistencyRule.entryDebitAndCredit => const {'budget_entries'},
  OcptConsistencyRule.windowEndsBeforeStart => const {
    'person_unavailabilities',
    'location_availabilities',
    'budget_allowances',
    'tasks',
  },
  OcptConsistencyRule.commitmentLineInOtherPoste => const {'budget_commitments'},
};

/// Get the production modes some rule of consistency can raise an alert in: where the rows the
/// rules are about are edited (`ocptConflictModeOfTable`). The screenplay never has any.
Set<OcptWorkspaceMode> ocptConsistencyModes() => {
  for (final rule in OcptConsistencyRule.values)
    for (final table in ocptConsistencyRuleTables(rule)) ?ocptConflictModeOfTable(table),
}..remove(OcptWorkspaceMode.screenplay);

/// Tell whether some rule of consistency can raise an alert in [mode]: only then does the mode
/// offer an `Alerts` tab (or section) at all.
bool ocptModeHasConsistencyAlerts(OcptWorkspaceMode mode) => ocptConsistencyModes().contains(mode);
