// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

import '../ocpt_floor_plan_sheet_test_doubles.dart';

/// Build the shot [position] of the sequence `scene`.
OcptShot _shot(int position) => OcptShot(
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
  notes: "",
  locationNotes: "",
  needsCheck: false,
  checkReason: null,
  characters: const [],
  coverageRanges: const [],
  code: "1/${position + 1}",
  averageDifficulty: 1,
);

/// Build the sequence `scene`, holding the shots 0 and 1.
OcptSceneShotSequence _sequence() => OcptSceneShotSequence(
  sceneId: "scene",
  heading: "INT. KITCHEN - DAY",
  sceneNumber: null,
  displaySceneNumber: "1",
  charStart: 0,
  charEnd: 10,
  shots: [_shot(0), _shot(1)],
);

/// Run the tests of the floor plan the on-set mode shows.
void main() {
  group("ocptOnSetFloorPlanSheetOf", () {
    test("draws the set's own shapes and the shot's cameras, numbered by the shot's rank", () {
      final snapshot = OcptFloorPlanSnapshot.build(
        screenplayId: "screenplay",
        setsBySceneId: {
          "scene": [
            caseOf(
              symbols: [
                testSymbol(id: "table", layer: OcptFloorPlanLayer.set),
                testSymbol(
                  id: "camera-1",
                  shotId: "shot-1",
                  layer: OcptFloorPlanLayer.cameras,
                  xM: 2,
                ),
                testSymbol(id: "camera-0", shotId: "shot-0", layer: OcptFloorPlanLayer.cameras),
              ],
            ),
          ],
        },
      );

      final sheet = ocptOnSetFloorPlanSheetOf(
        snapshot: snapshot,
        sequence: _sequence(),
        shotId: "shot-1",
      );

      expect(sheet, isNotNull);
      expect(sheet!.symbols.map((symbol) => symbol.symbolId), containsAll(["table", "camera-1"]));
      expect(sheet.symbols.map((symbol) => symbol.symbolId), isNot(contains("camera-0")));
      expect(sheet.symbols.firstWhere((symbol) => symbol.symbolId == "camera-1").cameraLabel, "2");
    });

    test("prefers the linked set holding the shot's own cameras over an earlier one", () {
      final snapshot = OcptFloorPlanSnapshot.build(
        screenplayId: "screenplay",
        setsBySceneId: {
          "scene": [
            caseOf(
              symbols: [testSymbol(id: "first-table", layer: OcptFloorPlanLayer.set)],
            ),
            caseOf(
              symbols: [
                testSymbol(id: "second-table", layer: OcptFloorPlanLayer.set),
                testSymbol(
                  id: "second-camera",
                  shotId: "shot-1",
                  layer: OcptFloorPlanLayer.cameras,
                ),
              ],
            ),
          ],
        },
      );

      final sheet = ocptOnSetFloorPlanSheetOf(
        snapshot: snapshot,
        sequence: _sequence(),
        shotId: "shot-1",
      );
      final other = ocptOnSetFloorPlanSheetOf(
        snapshot: snapshot,
        sequence: _sequence(),
        shotId: "shot-0",
      );

      expect(sheet!.symbols.map((symbol) => symbol.symbolId), contains("second-camera"));
      // A shot with no symbol of its own falls back on the first set that has anything to draw.
      expect(other!.symbols.map((symbol) => symbol.symbolId), contains("first-table"));
    });

    test("answers nothing when the sequence has no set, or the set holds nothing to draw", () {
      final empty = OcptFloorPlanSnapshot.build(
        screenplayId: "screenplay",
        setsBySceneId: {
          "scene": [caseOf()],
        },
      );
      final none = OcptFloorPlanSnapshot.build(screenplayId: "screenplay", setsBySceneId: {});

      expect(
        ocptOnSetFloorPlanSheetOf(snapshot: empty, sequence: _sequence(), shotId: "shot-0"),
        isNull,
      );
      expect(
        ocptOnSetFloorPlanSheetOf(snapshot: none, sequence: _sequence(), shotId: "shot-0"),
        isNull,
      );
    });
  });
}
