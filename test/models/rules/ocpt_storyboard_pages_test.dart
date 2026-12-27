// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_pages.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// Build the shot [id] of code [code], recorded in [recordingFormat].
OcptShot _shot(String id, String code, [String recordingFormat = "4K"]) => OcptShot(
  id: id,
  screenplayId: "screenplay",
  sceneId: "scene",
  orphanedHeading: null,
  position: 0,
  shotSize: "",
  abbreviation: "",
  framing: "",
  cameraMove: "",
  lens: "",
  recordingFormat: recordingFormat,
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
  code: code,
  averageDifficulty: 1,
);

/// Build the panel [id] of the shot [shotId], holding an image unless [hasImage] is false.
OcptStoryboardPanel _panel(String id, String shotId, {bool hasImage = true}) => OcptStoryboardPanel(
  id: id,
  shotId: shotId,
  sortKey: id,
  imageAssetId: hasImage ? "asset-$id" : null,
  imageFiles: hasImage
      ? OcptAssetImageFiles.read(
          projectFilePath: "",
          path: "/missing/$id.png",
          imagePath: ocptAssetLocalPathOf("", "/missing/$id.png"),
        )
      : null,
  comment: "",
  annotations: const [],
);

/// Run the tests of the pages a storyboard is read as.
void main() {
  test("list the panels in the order of the shots then of the panels", () {
    final pages = ocptStoryboardPagesOf(
      shots: [_shot("first", "12/1", "2.39:1"), _shot("second", "12/2")],
      panelsByShotId: {
        "second": [_panel("c", "second")],
        "first": [_panel("a", "first"), _panel("b", "first")],
      },
    );

    expect([for (final page in pages) page.panel.id], ["a", "b", "c"]);
    expect([for (final page in pages) page.shotId], ["first", "first", "second"]);
    expect([for (final page in pages) page.shotCode], ["12/1", "12/1", "12/2"]);
    expect([for (final page in pages) "${page.rank}/${page.total}"], ["1/2", "2/2", "1/1"]);
    expect([for (final page in pages) page.aspectRatio], [2.39, 2.39, 16 / 9]);
  });

  test("give nothing for a shot with no panel", () {
    final pages = ocptStoryboardPagesOf(
      shots: [_shot("first", "12/1"), _shot("second", "12/2")],
      panelsByShotId: {
        "second": [_panel("c", "second")],
        "first": const [],
      },
    );

    expect([for (final page in pages) page.shotId], ["second"]);
  });

  test("give no page to a panel without image, which keeps its place in the numbering", () {
    final pages = ocptStoryboardPagesOf(
      shots: [_shot("first", "12/1"), _shot("second", "12/2")],
      panelsByShotId: {
        "first": [_panel("a", "first", hasImage: false), _panel("b", "first")],
        "second": [_panel("c", "second", hasImage: false)],
      },
    );

    expect([for (final page in pages) page.panel.id], ["b"]);
    expect([for (final page in pages) "${page.rank}/${page.total}"], ["2/2"]);
  });
}
