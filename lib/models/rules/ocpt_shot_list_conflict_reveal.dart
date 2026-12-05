// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';

/// What the shot list selects to bring an object a conflict is about into view.
class OcptShotListObjectTarget extends Equatable {
  /// The id of the sequence (the scene) to select.
  final String sequenceId;

  /// The id of the shot to select, or null to select the sequence alone.
  final String? shotId;

  /// The id of the floor plan set to select, or null when the object is not on a floor plan.
  final String? setId;

  /// The centre view to open, or null to keep the one on screen.
  final OcptShotListCentreView? view;

  /// Class constructor
  const OcptShotListObjectTarget({required this.sequenceId, this.shotId, this.setId, this.view});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sequenceId, shotId, setId, view];
}

/// Get what the shot list selects for the object [request] names, or null when neither the object
/// nor anything that holds it is shown by the mode.
///
/// The nearest live object that has a place on screen wins: a deleted panel brings up its shot, a
/// deleted shot its sequence. A panel and an annotation open the board, a floor plan and what is
/// drawn on it open the floor plans on the right set, and the sequence a set is shown in is
/// [currentSequenceId] when it holds it, the first one that does otherwise.
OcptShotListObjectTarget? ocptShotListObjectTargetOf({
  required OcptConflictGoToRequest request,
  required List<OcptShotSequence> sequences,
  required OcptFloorPlanSnapshot? floorPlanSnapshot,
  required String? currentSequenceId,
}) {
  OcptShotListCentreView? view;
  String? setId;
  for (final step in request.liveStepsInnermostFirst) {
    switch (step.tableName) {
      case 'storyboard_annotations' || 'storyboard_panels':
        view ??= OcptShotListCentreView.board;
      case 'floor_plan_symbols' || 'floor_plan_arrows':
        view ??= OcptShotListCentreView.floorPlans;
      case 'floor_plan_sets' || 'sets':
        view ??= OcptShotListCentreView.floorPlans;
        setId ??= step.rowId;
        final sequenceId = _sequenceShowingSet(floorPlanSnapshot, setId, currentSequenceId);
        if (sequenceId != null) {
          return OcptShotListObjectTarget(
            sequenceId: sequenceId,
            setId: setId,
            view: OcptShotListCentreView.floorPlans,
          );
        }
      case 'shots':
        for (final sequence in sequences) {
          if (sequence.shots.any((shot) => shot.id == step.rowId)) {
            return OcptShotListObjectTarget(
              sequenceId: sequence.id,
              shotId: step.rowId,
              view: view == OcptShotListCentreView.floorPlans ? null : view,
            );
          }
        }
      case 'scenes':
        if (sequences.any((sequence) => sequence.id == step.rowId)) {
          return OcptShotListObjectTarget(sequenceId: step.rowId);
        }
    }
  }

  return null;
}

/// Get the id of the sequence that shows the floor plan set [setId]: [currentSequenceId] when it
/// does, the first one that does otherwise, or null when none does.
String? _sequenceShowingSet(
  OcptFloorPlanSnapshot? snapshot,
  String setId,
  String? currentSequenceId,
) {
  if (snapshot == null) {
    return null;
  }

  if (currentSequenceId != null &&
      snapshot.setsOfScene(currentSequenceId).any((set) => set.id == setId)) {
    return currentSequenceId;
  }

  for (final entry in snapshot.setsBySceneId.entries) {
    if (entry.value.any((set) => set.id == setId)) {
      return entry.key;
    }
  }

  return null;
}
