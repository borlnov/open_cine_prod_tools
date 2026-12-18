// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_floor_plan_set.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_sheet.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';

/// Get the floor plan the on-set mode shows for the shot [shotId] of [sequence], read from
/// [snapshot], the floor plans of the sequence's episode: the plan of the set linked to the
/// sequence that holds a symbol of this very shot (its cameras, its characters or its lights), else
/// of the first linked set that holds anything to draw, under the shot's own focus (the cameras
/// numbered by the shots' rank in the sequence), or null when none of the sequence's sets has a
/// plan.
OcptFloorPlanSheet? ocptOnSetFloorPlanSheetOf({
  required OcptFloorPlanSnapshot snapshot,
  required OcptSceneShotSequence sequence,
  required String shotId,
}) {
  final imageShots = sequence.imageShots;
  final shotRankByShotId = <String, int>{
    for (var index = 0; index < imageShots.length; index++) imageShots[index].id: index + 1,
  };

  final sets = snapshot.setsOfScene(sequence.sceneId);
  final ownSet = sets.where((set) => set.symbols.any((symbol) => symbol.shotId == shotId));
  for (final floorPlanSet in [...ownSet, ...sets]) {
    final sheet = _sheetOf(floorPlanSet, sequence.sceneId, shotId, shotRankByShotId);
    if (sheet.symbols.isNotEmpty) {
      return sheet;
    }
  }

  return null;
}

/// Build the sheet [floorPlanSet] draws for [shotId] in the sequence [sceneId].
OcptFloorPlanSheet _sheetOf(
  OcptFloorPlanSet floorPlanSet,
  String sceneId,
  String shotId,
  Map<String, int> shotRankByShotId,
) => OcptFloorPlanSheet.of(
  floorPlanSet: floorPlanSet,
  focusSceneId: sceneId,
  focusShotId: shotId,
  shotRankByShotId: shotRankByShotId,
);
