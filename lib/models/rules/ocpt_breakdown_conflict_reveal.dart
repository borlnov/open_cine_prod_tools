// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';

/// Get the id of the scene the breakdown selects to bring the object [request] names into view: the
/// nearest live scene that holds it (a tag, a scene's element link or its breakdown sheet are
/// shown on their scene), or null when none of them is among [sceneIds].
String? ocptBreakdownSceneIdOf(OcptConflictGoToRequest request, Set<String> sceneIds) {
  for (final step in request.liveStepsInnermostFirst) {
    if (step.tableName == 'scenes' && sceneIds.contains(step.rowId)) {
      return step.rowId;
    }
  }

  return null;
}
