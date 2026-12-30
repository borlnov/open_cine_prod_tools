// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';

/// Get what the production mode selects for the object [request] names: the nearest live task or
/// milestone (an assignment brings up its task, a deleted task its milestone), or null when there
/// is none.
OcptProductionSelection? ocptProductionSelectionOfConflict(OcptConflictGoToRequest request) {
  for (final step in request.liveStepsInnermostFirst) {
    final selection = switch (step.tableName) {
      'tasks' => OcptProductionTaskSelection(step.rowId),
      'milestones' => OcptProductionMilestoneSelection(step.rowId),
      _ => null,
    };
    if (selection != null) {
      return selection;
    }
  }

  return null;
}
