// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_floor_plan_pdf_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_arrow.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_set.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_symbol.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_arrow_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_set_element_shape.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// A minimal, valid 1×1 white PNG — small enough to embed in a test, real enough for the `pdf`
/// package's own decoder to accept it as a `pw.MemoryImage`.
final Uint8List _onePixelPng = base64Decode(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=",
);

/// Every localized string of the document, filled with recognisable placeholders.
const _labels = OcptFloorPlanLabels(
  fileNameSuffix: "floor plans",
  documentTitle: "Floor plans",
  shotSizeLabel: "Shot size",
  framingLabel: "Framing",
  cameraMoveLabel: "Camera move",
  lensLabel: "Lens",
  recordingFormatLabel: "Format",
  castLabel: "Cast",
  statusLabels: {
    OcptShotStatus.toShoot: "To shoot",
    OcptShotStatus.shot: "Shot",
    OcptShotStatus.retake: "Retake",
  },
  sequenceTitles: {"scene-1": "Sequence 1"},
  noCameraNote: "No camera placed on this set yet.",
  scaleBarUnitLabel: "m",
);

/// Builds an [OcptShot] test double with sensible defaults for the fields a given test does not
/// care about.
OcptShot _buildShot({required String id, required String code}) => OcptShot(
  id: id,
  screenplayId: "screenplay",
  sceneId: "scene-1",
  orphanedHeading: null,
  position: 0,
  shotSize: "Medium shot",
  abbreviation: "PM",
  framing: "Front",
  cameraMove: "Static",
  lens: "35mm",
  recordingFormat: "",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: OcptShotStatus.toShoot,
  difficultySet: 0,
  difficultyCamera: 0,
  difficultyActing: 0,
  difficultySound: 0,
  notes: "",
  locationNotes: "",
  needsCheck: false,
  checkReason: null,
  characters: const ["ROLE A"],
  coverageRanges: const [],
  code: code,
  averageDifficulty: 0,
);

/// Builds a camera symbol on [setId] for [shotId].
OcptFloorPlanSymbol _cameraSymbolOf({
  required String id,
  required String setId,
  required String shotId,
  double xM = 0,
  double yM = 0,
  double? fovDeg,
  double? fovReachM,
}) => OcptFloorPlanSymbol(
  id: id,
  setId: setId,
  sceneId: null,
  shotId: shotId,
  layer: OcptFloorPlanLayer.cameras,
  sortKey: "a",
  xM: xM,
  yM: yM,
  rotationDeg: 0,
  widthM: null,
  heightM: null,
  fovDeg: fovDeg,
  fovReachM: fovReachM,
  label: "",
  setElementShape: null,
  overridesSymbolId: null,
  isHidden: false,
);

/// Builds a character symbol on [setId] for [shotId].
OcptFloorPlanSymbol _characterSymbolOf({
  required String id,
  required String setId,
  required String shotId,
  double xM = 0,
  double yM = 0,
}) => OcptFloorPlanSymbol(
  id: id,
  setId: setId,
  sceneId: null,
  shotId: shotId,
  layer: OcptFloorPlanLayer.characters,
  sortKey: "b",
  xM: xM,
  yM: yM,
  rotationDeg: 0,
  widthM: null,
  heightM: null,
  fovDeg: null,
  fovReachM: null,
  label: "Sam",
  setElementShape: null,
  overridesSymbolId: null,
  isHidden: false,
);

/// A sequence-scoped character symbol on [setId] — never ghosted, always drawn (on the bare-décor
/// page too, since it carries no `shotId`), unlike [_characterSymbolOf]'s own shot-scoped one.
OcptFloorPlanSymbol _sequenceCharacterSymbolOf({required String id, required String setId}) =>
    OcptFloorPlanSymbol(
      id: id,
      setId: setId,
      sceneId: null,
      shotId: null,
      layer: OcptFloorPlanLayer.characters,
      sortKey: "a",
      xM: 0,
      yM: 0,
      rotationDeg: 0,
      widthM: null,
      heightM: null,
      fovDeg: null,
      fovReachM: null,
      label: "Sam",
      setElementShape: null,
      overridesSymbolId: null,
      isHidden: false,
    );

/// A sequence-scoped décor symbol on [setId], drawn as [shape] (defaulting to freeform, today's
/// generic look, when unset).
OcptFloorPlanSymbol _setSymbolOf({
  required String id,
  required String setId,
  OcptFloorPlanSetElementShape? shape,
}) => OcptFloorPlanSymbol(
  id: id,
  setId: setId,
  sceneId: null,
  shotId: null,
  layer: OcptFloorPlanLayer.set,
  sortKey: "a",
  xM: 0,
  yM: 0,
  rotationDeg: 0,
  widthM: 2,
  heightM: 1,
  fovDeg: null,
  fovReachM: null,
  label: "wall",
  setElementShape: shape,
  overridesSymbolId: null,
  isHidden: false,
);

/// A movement arrow between two symbols of [setId], curved when [ctrlXM]/[ctrlYM] are set,
/// straight otherwise.
OcptFloorPlanArrow _movementArrowOf({
  required String id,
  required String setId,
  required String shotId,
  required String fromSymbolId,
  required String toSymbolId,
  double? ctrlXM,
  double? ctrlYM,
}) => OcptFloorPlanArrow(
  id: id,
  setId: setId,
  shotId: shotId,
  kind: OcptFloorPlanArrowKind.movement,
  fromSymbolId: fromSymbolId,
  toSymbolId: toSymbolId,
  label: "",
  ctrlXM: ctrlXM,
  ctrlYM: ctrlYM,
);

/// Run the tests of [OcptFloorPlanPdfService].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = OcptFloorPlanPdfService(logger: const SilentLogger());
  const pageSetup = OcptPageSetup.standard();

  late Directory tempDir;
  late String imagePath;
  late String missingPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_floor_plan_pdf_test_");
    imagePath = "${tempDir.path}/underlay.png";
    await File(imagePath).writeAsBytes(_onePixelPng);
    missingPath = "${tempDir.path}/gone.png";
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  /// A shot list of one sequence holding [shotCount] shots, each named `shot-<n>`/`n/n`.
  OcptShotListSnapshot snapshotOf(int shotCount) => OcptShotListSnapshot.build(
    screenplayId: "screenplay",
    sequences: [
      OcptSceneShotSequence(
        sceneId: "scene-1",
        heading: "INT. KITCHEN - DAY",
        sceneNumber: null,
        displaySceneNumber: "1",
        charStart: 0,
        charEnd: 100,
        shots: [for (var i = 0; i < shotCount; i++) _buildShot(id: "shot-$i", code: "1/${i + 1}")],
      ),
    ],
  );

  OcptFloorPlanSet buildCase({
    required String id,
    List<OcptFloorPlanSymbol> symbols = const [],
    List<OcptFloorPlanArrow> arrows = const [],
    String? underlayPath,
    double underlayRotationDeg = 0,
    OcptAssetImageFiles? underlayFiles,
  }) => OcptFloorPlanSet(
    id: id,
    name: "Kitchen",
    underlayAssetId: underlayPath == null ? null : "underlay-asset",
    underlayFiles:
        underlayFiles ??
        (underlayPath == null
            ? null
            : OcptAssetImageFiles.read(
                projectFilePath: "",
                path: underlayPath,
                imagePath: ocptAssetLocalPathOf("", underlayPath),
              )),
    underlayXM: underlayPath == null ? null : 0,
    underlayYM: underlayPath == null ? null : 0,
    underlayWidthM: underlayPath == null ? null : 3,
    underlayHeightM: underlayPath == null ? null : 2,
    underlayRotationDeg: underlayPath == null ? null : underlayRotationDeg,
    symbols: symbols,
    arrows: arrows,
  );

  Future<Uint8List> generate({
    required OcptShotListSnapshot snapshot,
    required OcptFloorPlanSnapshot floorPlanSnapshot,
  }) => service.generate(
    snapshot: snapshot,
    floorPlanSnapshot: floorPlanSnapshot,
    pageSetup: pageSetup,
    labels: _labels,
    projectName: "My Movie",
  );

  group("generate", () {
    test("produces bytes starting with the %PDF magic string", () async {
      final bytes = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(
                id: "case-1",
                symbols: [_setSymbolOf(id: "sym-1", setId: "case-1")],
              ),
            ],
          },
        ),
      );

      expect(bytes, isNotEmpty);
      expect(ascii.decode(bytes.sublist(0, 4)), "%PDF");
    });

    test("a set with no camera anywhere prints exactly one bare-décor page", () async {
      final bytes = await generate(
        snapshot: snapshotOf(2),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(
                id: "case-1",
                symbols: [_setSymbolOf(id: "sym-1", setId: "case-1")],
              ),
            ],
          },
        ),
      );

      expect(_pageCount(bytes), 1);
    });

    test(
      "one page per shot that has a camera placed on this set, not per shot of the sequence",
      () async {
        // 3 shots, only shot-0 and shot-2 have a camera on case-1: exactly 2 pages, never 3 or 1.
        final bytes = await generate(
          snapshot: snapshotOf(3),
          floorPlanSnapshot: OcptFloorPlanSnapshot.build(
            screenplayId: "screenplay",
            setsBySceneId: {
              "scene-1": [
                buildCase(
                  id: "case-1",
                  symbols: [
                    _cameraSymbolOf(id: "cam-0", setId: "case-1", shotId: "shot-0"),
                    _cameraSymbolOf(id: "cam-2", setId: "case-1", shotId: "shot-2"),
                  ],
                ),
              ],
            },
          ),
        );

        expect(_pageCount(bytes), 2);
      },
    );

    test("several sets of the same sequence each contribute their own pages", () async {
      final bytes = await generate(
        snapshot: snapshotOf(3),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(
                id: "case-1",
                symbols: [
                  _cameraSymbolOf(id: "cam-0", setId: "case-1", shotId: "shot-0"),
                  _cameraSymbolOf(id: "cam-2", setId: "case-1", shotId: "shot-2"),
                ],
              ),
              buildCase(
                id: "case-2",
                symbols: [_setSymbolOf(id: "sym-1", setId: "case-2")],
              ),
            ],
          },
        ),
      );

      // case-1: 2 camera pages; case-2: 1 bare-décor page.
      expect(_pageCount(bytes), 3);
    });

    test("the orphan group has no scene and so contributes no page", () async {
      final snapshot = OcptShotListSnapshot.build(
        screenplayId: "screenplay",
        sequences: [
          OcptOrphanShotSequence(
            shots: [_buildShot(id: "shot-orphan", code: "0/1")],
          ),
        ],
      );

      final bytes = await generate(
        snapshot: snapshot,
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: const {},
        ),
      );

      expect(_pageCount(bytes), 0);
    });
  });

  group("what the floor plan draws", () {
    test("a set with a camera draws differently from the very same set with none", () async {
      OcptFloorPlanSnapshot snapshotWith(List<OcptFloorPlanSymbol> symbols) =>
          OcptFloorPlanSnapshot.build(
            screenplayId: "screenplay",
            setsBySceneId: {
              "scene-1": [buildCase(id: "case-1", symbols: symbols)],
            },
          );

      final withCamera = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotWith([
          _cameraSymbolOf(id: "cam-0", setId: "case-1", shotId: "shot-0"),
        ]),
      );
      final withoutCamera = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotWith(const []),
      );

      expect(_contentStreams(withCamera), isNot(_contentStreams(withoutCamera)));
    });

    test("moving a camera relative to a fixed décor anchor draws differently again", () async {
      // A lone symbol would always draw at the very same spot: the page's fit-to-content layout
      // recentres its own bounding box on whatever is placed, so only a symbol's position
      // *relative to another one* can ever change what a page draws.
      OcptFloorPlanSnapshot snapshotAt(double xM) => OcptFloorPlanSnapshot.build(
        screenplayId: "screenplay",
        setsBySceneId: {
          "scene-1": [
            buildCase(
              id: "case-1",
              symbols: [
                _setSymbolOf(id: "sym-1", setId: "case-1"),
                _cameraSymbolOf(id: "cam-0", setId: "case-1", shotId: "shot-0", xM: xM),
              ],
            ),
          ],
        },
      );

      final first = await generate(snapshot: snapshotOf(1), floorPlanSnapshot: snapshotAt(1));
      final second = await generate(snapshot: snapshotOf(1), floorPlanSnapshot: snapshotAt(4));

      expect(_contentStreams(first), isNot(_contentStreams(second)));
    });

    test("a camera's own field-of-view wedge angle changes what its own page draws", () async {
      OcptFloorPlanSnapshot snapshotOfFov(double fovDeg) => OcptFloorPlanSnapshot.build(
        screenplayId: "screenplay",
        setsBySceneId: {
          "scene-1": [
            buildCase(
              id: "case-1",
              symbols: [
                _cameraSymbolOf(id: "cam-0", setId: "case-1", shotId: "shot-0", fovDeg: fovDeg),
              ],
            ),
          ],
        },
      );

      final narrow = await generate(snapshot: snapshotOf(1), floorPlanSnapshot: snapshotOfFov(20));
      final wide = await generate(snapshot: snapshotOf(1), floorPlanSnapshot: snapshotOfFov(160));

      expect(_contentStreams(narrow), isNot(_contentStreams(wide)));
    });

    test(
      "a camera's own field-of-view reach sets its wedge's own depth, unaffected by its angle",
      () async {
        OcptFloorPlanSnapshot snapshotOfFov({required double fovDeg, required double fovReachM}) =>
            OcptFloorPlanSnapshot.build(
              screenplayId: "screenplay",
              setsBySceneId: {
                "scene-1": [
                  buildCase(
                    id: "case-1",
                    symbols: [
                      _cameraSymbolOf(
                        id: "cam-0",
                        setId: "case-1",
                        shotId: "shot-0",
                        fovDeg: fovDeg,
                        fovReachM: fovReachM,
                      ),
                    ],
                  ),
                ],
              },
            );

        final narrow = await generate(
          snapshot: snapshotOf(1),
          floorPlanSnapshot: snapshotOfFov(fovDeg: 20, fovReachM: 2),
        );
        final wide = await generate(
          snapshot: snapshotOf(1),
          floorPlanSnapshot: snapshotOfFov(fovDeg: 140, fovReachM: 2),
        );

        final narrowPoints = _wedgeTrianglePoints(_inflatedContentOf(narrow));
        final widePoints = _wedgeTrianglePoints(_inflatedContentOf(wide));

        // The wedge's own depth: how far, along the page's own Y axis, its far corners sit from
        // its own tip (the camera is unrotated, so this is the wedge's own axial height exactly).
        double depthOf(List<(double, double)> points) =>
            ((points[0].$2 - points[1].$2).abs() + (points[0].$2 - points[2].$2).abs()) / 2;

        // Same stored reach, two very different angles: the wedge's own depth must be identical —
        // the bug this guards against let a wide angle's own far corners sit much closer to the
        // lens than a narrow angle's own, at the very same stored reach (an edge-length wedge
        // rather than a fixed-height one).
        expect(depthOf(narrowPoints), closeTo(depthOf(widePoints), 0.01));

        // The angle did change something real: the corners' own spread (how far apart they sit)
        // is far wider for the wide angle than for the narrow one, at that same depth.
        final narrowSpread = (narrowPoints[1].$1 - narrowPoints[2].$1).abs();
        final wideSpread = (widePoints[1].$1 - widePoints[2].$1).abs();
        expect(wideSpread, greaterThan(narrowSpread * 2));
      },
    );

    test("each décor primitive draws its own page", () async {
      OcptFloorPlanSnapshot snapshotOfShape(OcptFloorPlanSetElementShape shape) =>
          OcptFloorPlanSnapshot.build(
            screenplayId: "screenplay",
            setsBySceneId: {
              "scene-1": [
                buildCase(
                  id: "case-1",
                  symbols: [_setSymbolOf(id: "sym-1", setId: "case-1", shape: shape)],
                ),
              ],
            },
          );

      final wall = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotOfShape(OcptFloorPlanSetElementShape.wall),
      );
      final door = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotOfShape(OcptFloorPlanSetElementShape.door),
      );
      final furniture = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotOfShape(OcptFloorPlanSetElementShape.furniture),
      );
      final freeform = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotOfShape(OcptFloorPlanSetElementShape.freeform),
      );

      expect(_contentStreams(wall), isNot(_contentStreams(door)));
      expect(_contentStreams(door), isNot(_contentStreams(furniture)));
      expect(_contentStreams(furniture), isNot(_contentStreams(freeform)));
      expect(_contentStreams(freeform), isNot(_contentStreams(wall)));
    });

    test("a curved movement arrow draws differently from a straight one", () async {
      OcptFloorPlanSnapshot snapshotOfArrow({double? ctrlXM, double? ctrlYM}) =>
          OcptFloorPlanSnapshot.build(
            screenplayId: "screenplay",
            setsBySceneId: {
              "scene-1": [
                buildCase(
                  id: "case-1",
                  symbols: [
                    _cameraSymbolOf(id: "cam-0", setId: "case-1", shotId: "shot-0"),
                    _characterSymbolOf(
                      id: "char-0",
                      setId: "case-1",
                      shotId: "shot-0",
                      xM: 2,
                      yM: 2,
                    ),
                  ],
                  arrows: [
                    _movementArrowOf(
                      id: "arrow-1",
                      setId: "case-1",
                      shotId: "shot-0",
                      fromSymbolId: "char-0",
                      toSymbolId: "cam-0",
                      ctrlXM: ctrlXM,
                      ctrlYM: ctrlYM,
                    ),
                  ],
                ),
              ],
            },
          );

      final straight = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotOfArrow(),
      );
      final curved = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotOfArrow(ctrlXM: 3, ctrlYM: -1),
      );

      expect(_contentStreams(straight), isNot(_contentStreams(curved)));
    });
  });

  group("the character glyph and the camera label pill", () {
    test(
      "a character's own facing indicator (rim notch and arms) never draws in plain white",
      () async {
        // Sequence-scoped, so it draws on the bare-décor page even with no camera anywhere on this
        // set — the one page this set's own symbols can ever draw with no camera label pill
        // (see the sibling test below) to also contribute a white fill/stroke of its own.
        final bytes = await generate(
          snapshot: snapshotOf(1),
          floorPlanSnapshot: OcptFloorPlanSnapshot.build(
            screenplayId: "screenplay",
            setsBySceneId: {
              "scene-1": [
                buildCase(
                  id: "case-1",
                  symbols: [_sequenceCharacterSymbolOf(id: "char-0", setId: "case-1")],
                ),
              ],
            },
          ),
        );

        final inflated = _inflatedContentOf(bytes);

        expect(inflated, isNot(contains("1 1 1 rg")));
        expect(inflated, isNot(contains("1 1 1 RG")));
      },
    );

    test("a camera's own derived label draws white text on a filled pill; a page with no camera "
        "never draws that white at all", () async {
      final withCamera = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(
                id: "case-1",
                symbols: [_cameraSymbolOf(id: "cam-0", setId: "case-1", shotId: "shot-0")],
              ),
            ],
          },
        ),
      );
      final setOnly = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(
                id: "case-1",
                symbols: [_setSymbolOf(id: "sym-1", setId: "case-1")],
              ),
            ],
          },
        ),
      );

      expect(_inflatedContentOf(withCamera), contains("1 1 1 rg"));
      expect(_inflatedContentOf(setOnly), isNot(contains("1 1 1 rg")));
    });
  });

  group("the underlay", () {
    OcptFloorPlanSnapshot snapshotWithUnderlay(
      String? underlayPath, {
      double rotationDeg = 0,
      OcptAssetImageFiles? files,
    }) => OcptFloorPlanSnapshot.build(
      screenplayId: "screenplay",
      setsBySceneId: {
        "scene-1": [
          buildCase(
            id: "case-1",
            symbols: [_setSymbolOf(id: "sym-1", setId: "case-1")],
            underlayPath: underlayPath,
            underlayRotationDeg: rotationDeg,
            underlayFiles: files,
          ),
        ],
      },
    );

    test(
      "a set whose underlay file resolves draws differently from one whose file is missing",
      () async {
        final resolved = await generate(
          snapshot: snapshotOf(1),
          floorPlanSnapshot: snapshotWithUnderlay(imagePath),
        );
        final missing = await generate(
          snapshot: snapshotOf(1),
          floorPlanSnapshot: snapshotWithUnderlay(missingPath),
        );

        expect(_contentStreams(resolved), isNot(_contentStreams(missing)));
      },
    );

    test("an owned underlay prints its image, else its thumbnail", () async {
      final projectFilePath = "${tempDir.path}/movie.ocpt";
      final path = ocptOwnedImageRelativePath(
        assetId: "asset-1",
        contentDigest: "0123456789abcdef",
      );
      Future<Uint8List> generateNow() => generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotWithUnderlay(
          path,
          files: OcptAssetImageFiles.read(
            projectFilePath: projectFilePath,
            path: path,
            imagePath: ocptAssetLocalPathOf(projectFilePath, path),
          ),
        ),
      );
      final without = await generateNow();

      for (final owned in [path, ocptOwnedImageThumbnailPathOf(path)]) {
        final file = File(ocptAssetLocalPathOf(projectFilePath, owned));
        await file.parent.create(recursive: true);
        await file.writeAsBytes(_onePixelPng);

        expect(_contentStreams(await generateNow()), isNot(_contentStreams(without)));
        await file.delete();
      }
    });

    test("a set with no underlay at all still exports without throwing", () async {
      final bytes = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotWithUnderlay(null),
      );

      expect(ascii.decode(bytes.sublist(0, 4)), "%PDF");
    });

    test("a rotated underlay still exports without throwing, and draws differently from an "
        "unrotated one", () async {
      final unrotated = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotWithUnderlay(imagePath),
      );
      final rotated = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: snapshotWithUnderlay(imagePath, rotationDeg: 30),
      );

      expect(ascii.decode(rotated.sublist(0, 4)), "%PDF");
      expect(_contentStreams(unrotated), isNot(_contentStreams(rotated)));
    });
  });

  group("overrides and hidden overrides — the printed page shows the effective plan alone", () {
    test("a visible override draws normally, in its own place — no dashed mark or ghost of the "
        "original prints", () async {
      final original = _setSymbolOf(id: "sym-original", setId: "case-1");
      final override = OcptFloorPlanSymbol(
        id: "sym-override",
        setId: "case-1",
        sceneId: "scene-1",
        shotId: null,
        layer: OcptFloorPlanLayer.set,
        sortKey: "b",
        xM: 3,
        yM: 3,
        rotationDeg: 0,
        widthM: 2,
        heightM: 1,
        fovDeg: null,
        fovReachM: null,
        label: "wall",
        setElementShape: OcptFloorPlanSetElementShape.wall,
        overridesSymbolId: original.id,
        isHidden: false,
      );

      // The override alone, at its own moved position — this is what a page drawing only the
      // override (no ghost of the original) must match.
      final overrideAlone = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(id: "case-1", symbols: [override]),
            ],
          },
        ),
      );

      final overrideAndOriginal = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(id: "case-1", symbols: [original, override]),
            ],
          },
        ),
      );

      expect(_contentStreams(overrideAndOriginal), _contentStreams(overrideAlone));
    });

    test("a hidden override prints nothing at all for that element — same page as if it were never "
        "placed", () async {
      final original = _setSymbolOf(id: "sym-original", setId: "case-1");
      final hiddenOverride = OcptFloorPlanSymbol(
        id: "sym-override",
        setId: "case-1",
        sceneId: "scene-1",
        shotId: null,
        layer: OcptFloorPlanLayer.set,
        sortKey: "b",
        xM: original.xM,
        yM: original.yM,
        rotationDeg: original.rotationDeg,
        widthM: original.widthM,
        heightM: original.heightM,
        fovDeg: null,
        fovReachM: null,
        label: original.label,
        setElementShape: original.setElementShape,
        overridesSymbolId: original.id,
        isHidden: true,
      );

      final withHiddenOverride = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [
              buildCase(id: "case-1", symbols: [original, hiddenOverride]),
            ],
          },
        ),
      );
      final withNoSetAtAll = await generate(
        snapshot: snapshotOf(1),
        floorPlanSnapshot: OcptFloorPlanSnapshot.build(
          screenplayId: "screenplay",
          setsBySceneId: {
            "scene-1": [buildCase(id: "case-1")],
          },
        ),
      );

      expect(_contentStreams(withHiddenOverride), _contentStreams(withNoSetAtAll));
    });
  });

  group("floorPlansFileName", () {
    test("joins the project name and the localized suffix", () {
      expect(
        service.floorPlansFileName(projectName: "My Movie", suffix: "floor plans"),
        "My Movie - floor plans.pdf",
      );
    });

    test("appends the episode tag last, after the suffix, when there is one", () {
      expect(
        service.floorPlansFileName(
          projectName: "My Movie",
          suffix: "floor plans",
          episodeTag: "ep. 2",
        ),
        "My Movie - floor plans - ep. 2.pdf",
      );
    });
  });
}

/// Counts a PDF's pages by counting its `/Type /Page` object markers (excluding `/Type /Pages`, the
/// tree node) — see `ocpt_scenario_coverage_pdf_service_test.dart`'s own copy of this helper.
int _pageCount(Uint8List bytes) {
  final text = latin1.decode(bytes, allowInvalid: true);
  return RegExp(r"/Type\s*/Page[^s]").allMatches(text).length;
}

/// The raw (still-compressed) bytes of every `stream`/`endstream` object in [bytes], in file order
/// — see `ocpt_scenario_coverage_pdf_service_test.dart`'s own copy of this helper for why this is a
/// boundary search rather than a full PDF parser.
List<String> _contentStreams(Uint8List bytes) {
  final text = latin1.decode(bytes, allowInvalid: true);
  final pattern = RegExp(r"stream\r?\n(.*?)endstream", dotAll: true);
  return [for (final match in pattern.allMatches(text)) match.group(1)!];
}

/// Every content stream of [bytes], inflated and joined — what a test greps a literal PDF
/// operator sequence (a colour's own `r g b rg`/`RG`) out of, since `Document` compresses every
/// stream by default. See `ocpt_scenario_coverage_pdf_service_test.dart`'s own copy of this
/// helper.
String _inflatedContentOf(Uint8List bytes) =>
    [for (final stream in _contentStreams(bytes)) _inflated(stream) ?? ""].join("\n");

/// [stream] inflated, or null when it is not a deflated stream at all.
String? _inflated(String stream) {
  String? inflated;
  try {
    inflated = latin1.decode(ZLibDecoder().convert(latin1.encode(stream)));
  } on FormatException {
    inflated = null;
  }
  return inflated;
}

/// The three points — tip, left corner, right corner, in that order — of the very first
/// `moveTo`/`lineTo`×2/`fillPath` triangle in [inflated]: the camera's own field-of-view wedge
/// fill, drawn before its own body and lens, and the only shape this file's own drawing code fills
/// after exactly two line segments (every other filled shape is a rect or an ellipse, drawn through
/// curve operators, never two bare `l`s).
List<(double, double)> _wedgeTrianglePoints(String inflated) {
  final match = RegExp(
    r"([-\d.]+)\s+([-\d.]+)\s+m\s+([-\d.]+)\s+([-\d.]+)\s+l\s+([-\d.]+)\s+([-\d.]+)\s+l\s+f",
  ).firstMatch(inflated);
  if (match == null) {
    throw StateError("no wedge fill triangle found in: $inflated");
  }
  double at(int i) => double.parse(match.group(i)!);
  return [(at(1), at(2)), (at(3), at(4)), (at(5), at(6))];
}
