// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photos_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_cascade_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import '../../../on_set_photo_test_doubles.dart';

/// Run the tests of the service of the continuity photos.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> deviceId() async => "device-a";

  final photos = OcptOnSetPhotosService(
    logger: const SilentLogger(),
    deviceId: deviceId,
    assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: deviceId),
  );

  late OcptProjectDatabase database;
  late Directory folder;
  late String projectPath;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp("ocpt_photos_service_");
    projectPath = p.join(folder.path, "movie.ocpt");
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: "screenplay-1",
            title: "Draft",
            updatedAt: DateTime.now(),
          ),
        );
    await database
        .into(database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(id: "shot-1", screenplayId: "screenplay-1", position: 0),
        );
    await database
        .into(database.ocptScenesTable)
        .insert(
          OcptScenesTableCompanion.insert(
            id: "scene-1",
            screenplayId: "screenplay-1",
            position: 0,
            heading: "INT. KITCHEN - DAY",
            charStart: 0,
            charEnd: 20,
          ),
        );
  });

  tearDown(() async {
    await database.close();
    await folder.delete(recursive: true);
  });

  Future<List<OcptAssetRow>> rows() => database.select(database.ocptAssetsTable).get();

  Future<String> add({String? shotId, String? sceneId, String caption = " Cup "}) async {
    final id = await photos
        .addPhoto(
          database: database,
          projectFilePath: projectPath,
          photo: testEncodedPhoto()!,
          shotId: shotId,
          sceneId: sceneId,
          topic: OcptOnSetTopic.props,
          caption: caption,
        )
        .maybeValueOrFail;

    return id!;
  }

  test("a photo writes its two files beside the project and a row naming them", () async {
    final id = await add(shotId: "shot-1");

    final row = (await rows()).single;
    final encoded = testEncodedPhoto()!;
    expect(row.id, id);
    expect(row.kind, OcptAssetKind.onSetPhoto);
    expect(row.shotId, "shot-1");
    expect(row.sceneId, isNull);
    expect(row.topic, OcptOnSetTopic.props);
    expect(row.label, "Cup");
    expect(row.contentDigest, encoded.contentDigest);
    expect(row.thumbnailDigest, encoded.thumbnailDigest);
    expect(row.byteLength, encoded.byteLength);
    expect(p.isRelative(row.path), isTrue);
    final image = File(ocptAssetLocalPathOf(projectPath, row.path));
    expect(image.readAsBytesSync(), encoded.imageBytes);
    expect(
      File(ocptAssetLocalPathOf(projectPath, ocptOnSetPhotoThumbnailPathOf(row.path))).existsSync(),
      isTrue,
    );
  });

  test("a photo about both a shot and a sequence, or neither, writes nothing", () async {
    final both = await photos
        .addPhoto(
          database: database,
          projectFilePath: projectPath,
          photo: testEncodedPhoto()!,
          shotId: "shot-1",
          sceneId: "scene-1",
          topic: OcptOnSetTopic.props,
        )
        .maybeValueOrFail;
    final neither = await photos
        .addPhoto(
          database: database,
          projectFilePath: projectPath,
          photo: testEncodedPhoto()!,
          topic: OcptOnSetTopic.props,
        )
        .maybeValueOrFail;

    expect(both, isNull);
    expect(neither, isNull);
    expect(await rows(), isEmpty);
  });

  test("removing a photo is a tombstone and leaves its files", () async {
    final id = await add(sceneId: "scene-1");
    final path = ocptAssetLocalPathOf(projectPath, (await rows()).single.path);

    await photos.removePhoto(database: database, photoId: id).okOrFail;

    expect((await rows()).single.isDeleted, isTrue);
    expect(await photos.loadPhotos(database: database).valueOrFail, isEmpty);
    expect(File(path).existsSync(), isTrue);
  });

  test("deleting the shot of a photo buries it, and leaves a sequence's photos", () async {
    await add(shotId: "shot-1");
    await add(sceneId: "scene-1", caption: "Whole");

    await database.transaction(
      () => OcptTakeCascadeOps.tombstoneTakesOfShots(
        database: database,
        shotIds: ["shot-1"],
        stamps: null,
      ),
    );

    final live = await photos.loadPhotos(database: database).valueOrFail;
    expect(live.single.label, "Whole");
  });

  test("a read-only preview refuses the write and writes no file", () async {
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    await photos
        .addPhoto(
          database: preview,
          projectFilePath: projectPath,
          photo: testEncodedPhoto()!,
          shotId: "shot-1",
          topic: OcptOnSetTopic.props,
        )
        .maybeValueOrFail;

    expect(await preview.select(preview.ocptAssetsTable).get(), isEmpty);
    expect(Directory(p.join(folder.path, "assets")).existsSync(), isFalse);
  });
}
