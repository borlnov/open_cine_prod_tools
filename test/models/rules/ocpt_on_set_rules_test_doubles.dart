// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_coverage_range.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';

/// Build a shot called [id], in the scene [sceneId], with the given [ranges] of coverage.
OcptShot onSetRuleShot({
  required String id,
  String? sceneId = "scene-1",
  List<OcptShotCoverageRange> ranges = const [],
  List<String> characters = const [],
  List<String> roleIds = const [],
  OcptShotStatus status = OcptShotStatus.toShoot,
  OcptSoundOnlyKind? soundOnlyKind,
  String shotSize = "Wide shot",
  String framing = "Eye level",
  bool needsCheck = false,
  String lens = "",
}) => OcptShot(
  id: id,
  screenplayId: "screenplay-1",
  sceneId: sceneId,
  orphanedHeading: sceneId == null ? "OLD HEADING" : null,
  position: 0,
  shotSize: shotSize,
  abbreviation: "WS",
  framing: framing,
  cameraMove: "",
  lens: lens,
  recordingFormat: "",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: status,
  difficultySet: 1,
  difficultyCamera: 1,
  difficultyActing: 1,
  difficultySound: 1,
  soundOnlyKind: soundOnlyKind,
  notes: "",
  locationNotes: "",
  needsCheck: needsCheck,
  checkReason: null,
  characters: characters,
  characterRoleIds: roleIds,
  coverageRanges: ranges,
  code: "1/1",
  averageDifficulty: 1,
);

/// Build the coverage range of [sceneId] from [startOffset] to [endOffset].
OcptShotCoverageRange onSetRuleRange(String sceneId, int startOffset, int endOffset) =>
    OcptShotCoverageRange(
      id: "range-$sceneId-$startOffset",
      sceneId: sceneId,
      startOffset: startOffset,
      endOffset: endOffset,
      coveredTextDigest: "digest",
      isStale: false,
    );

/// Build a scene sequence of [shots] whose text is the slice from [charStart] to [charEnd].
OcptSceneShotSequence onSetRuleSequence({
  required String sceneId,
  required String number,
  required String heading,
  required int charStart,
  required int charEnd,
  required List<OcptShot> shots,
}) => OcptSceneShotSequence(
  sceneId: sceneId,
  heading: heading,
  sceneNumber: null,
  displaySceneNumber: number,
  charStart: charStart,
  charEnd: charEnd,
  shots: shots,
);

/// Build a shot list of [sequences].
OcptShotListSnapshot onSetRuleShotList(List<OcptShotSequence> sequences) =>
    OcptShotListSnapshot.build(screenplayId: "screenplay-1", sequences: sequences);
