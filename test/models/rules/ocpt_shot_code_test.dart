// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shot_code.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';

/// Build a shot of sequence `2` at [position] within its own series, a planned sound-only take
/// when [soundOnlyKind] is given.
OcptShot _shot(int position, {OcptSoundOnlyKind? soundOnlyKind}) => OcptShot(
  id: "shot-$position",
  screenplayId: "screenplay",
  sceneId: "scene",
  orphanedHeading: null,
  position: position,
  shotSize: "",
  abbreviation: "",
  framing: "",
  cameraMove: "",
  lens: "",
  recordingFormat: "",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: OcptShotStatus.toShoot,
  difficultySet: 1,
  difficultyCamera: 1,
  difficultyActing: 1,
  difficultySound: 1,
  soundOnlyKind: soundOnlyKind,
  notes: "",
  locationNotes: "",
  needsCheck: false,
  checkReason: null,
  characters: const [],
  coverageRanges: const [],
  code: soundOnlyKind == null ? "2/${position + 1}" : "2/S${position + 1}",
  averageDifficulty: 1,
);

/// Run the tests of the shot code rules.
void main() {
  group("ocptShotSeriesRanksOf", () {
    test("counts each series on its own, in the order given", () {
      expect(ocptShotSeriesRanksOf([false, true, false, true, true]), [0, 0, 1, 1, 2]);
    });

    test("ranks image shots as if no sound-only take existed", () {
      expect(ocptShotSeriesRanksOf([true, false, false]), [0, 0, 1]);
      expect(ocptShotSeriesRanksOf([false, false]), [0, 1]);
    });

    test("answers nothing for an empty sequence", () {
      expect(ocptShotSeriesRanksOf(const []), isEmpty);
    });
  });

  group("shot labels", () {
    test("an image shot keeps its scene/rank code", () {
      final shot = _shot(2);

      expect(shot.code, "2/3");
      expect(ocptShotCodeLabel(shot, soundOnlyWord: "Sound only"), "2/3");
      expect(ocptShotRankLabel(shot, soundOnlyWord: "Sound only"), "3");
    });

    test("a sound-only take reads the sequence, the word and its own rank", () {
      final shot = _shot(0, soundOnlyKind: OcptSoundOnlyKind.ambience);

      expect(shot.isSoundOnly, isTrue);
      expect(shot.code, "2/S1");
      expect(ocptShotCodeLabel(shot, soundOnlyWord: "Son seul"), "2 · Son seul 1");
      expect(ocptShotRankLabel(shot, soundOnlyWord: "Son seul"), "Son seul 1");
      expect(ocptShotSceneNumberOf(shot), "2");
    });
  });

  group("ocptSoundOnlyCodeLabelOf", () {
    test("reads a neutral take code and leaves an image code alone", () {
      expect(ocptSoundOnlyCodeLabelOf("12A/S3", soundOnlyWord: "Son seul"), "12A · Son seul 3");
      expect(ocptSoundOnlyCodeLabelOf("2/3", soundOnlyWord: "Son seul"), isNull);
      expect(ocptSoundOnlyCodeLabelOf("", soundOnlyWord: "Son seul"), isNull);
    });
  });
}
