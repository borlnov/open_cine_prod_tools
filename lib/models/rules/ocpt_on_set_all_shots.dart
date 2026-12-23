// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_search.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// The shots of one sequence that match what the "All shots" sheet is asked for.
class OcptOnSetAllShotsGroup extends Equatable {
  /// The id of the sequence, or null for the group of the shots whose sequence was deleted.
  final String? sceneId;

  /// The words of the heading of the sequence (`3 · EXT. GARE – PARVIS – JOUR`), or null for the
  /// group of the shots whose sequence was deleted.
  final String? heading;

  /// The matching shots, in the order of the shot list.
  final List<OcptShot> shots;

  /// Class constructor
  const OcptOnSetAllShotsGroup({required this.sceneId, required this.heading, required this.shots});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [sceneId, heading, shots];
}

/// Tell whether [shot] has been shot: validated, or with at least one take recorded.
bool ocptOnSetIsShotShot(OcptShot shot, {required bool hasTakes}) =>
    shot.status == OcptShotStatus.shot || hasTakes;

/// Get the shots of every sequence of [shotLists] that match the sheet, grouped by sequence in
/// screenplay order, the sequences with no match left out.
///
/// [query] matches a shot when every word of it starts a word of what [searchTextOf] says of the
/// shot, the case and the accents not counting. With [isShotOnly], only the shots [hasTakesOf]
/// says have been shot stay ([ocptOnSetIsShotShot]). With [sceneId], only the shots of that
/// sequence stay.
List<OcptOnSetAllShotsGroup> ocptOnSetAllShots({
  required List<OcptShotListSnapshot> shotLists,
  required String query,
  required bool isShotOnly,
  required String? sceneId,
  required String Function(OcptShot shot) searchTextOf,
  required bool Function(OcptShot shot) hasTakesOf,
}) {
  final words = ocptResourcesSearchNormalized(query).split(" ").where((w) => w.isNotEmpty).toList();
  bool matches(OcptShot shot) {
    if (isShotOnly && !ocptOnSetIsShotShot(shot, hasTakes: hasTakesOf(shot))) {
      return false;
    }

    if (words.isEmpty) {
      return true;
    }

    final text = ocptResourcesSearchNormalized(searchTextOf(shot));

    return words.every((word) => ocptResourcesSearchHasWordStartingWith(text, word));
  }

  final groups = <OcptOnSetAllShotsGroup>[];
  for (final shotList in shotLists) {
    for (final sequence in shotList.sequences) {
      final isScene = sequence is OcptSceneShotSequence;
      if (sceneId != null && !(isScene && sequence.sceneId == sceneId)) {
        continue;
      }

      final shots = [
        for (final shot in sequence.shots)
          if (matches(shot)) shot,
      ];
      if (shots.isEmpty) {
        continue;
      }

      groups.add(
        OcptOnSetAllShotsGroup(
          sceneId: isScene ? sequence.sceneId : null,
          heading: isScene
              ? "${sequence.displaySceneNumber} · ${sequence.heading.toUpperCase()}"
              : null,
          shots: shots,
        ),
      );
    }
  }

  return groups;
}
