// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:path/path.dart' as p;

/// Run the tests of the files a picture asset has on this device.
void main() {
  late Directory directory;

  late String projectFilePath;

  final owned = ocptOwnedImageRelativePath(assetId: "asset-1", contentDigest: "0123456789abcdef");

  setUp(() async {
    directory = await Directory.systemTemp.createTemp("ocpt_asset_image_files_test_");
    projectFilePath = p.join(directory.path, "movie.ocpt");
  });

  tearDown(() => directory.delete(recursive: true));

  /// Write a file at [path], relative to the project.
  Future<String> write(String path) async {
    final file = File(ocptAssetLocalPathOf(projectFilePath, path));
    await file.parent.create(recursive: true);
    await file.writeAsBytes([1]);

    return file.path;
  }

  /// Read the files of the asset at [path].
  OcptAssetImageFiles read(String path) => OcptAssetImageFiles.read(
    projectFilePath: projectFilePath,
    path: path,
    imagePath: ocptAssetLocalPathOf(projectFilePath, path),
  );

  test("an owned picture is drawn large from its image and small from its thumbnail", () async {
    final image = await write(owned);
    final thumbnail = await write(ocptOwnedImageThumbnailPathOf(owned));

    final files = read(owned);

    expect(files.imagePath, image);
    expect(files.largePath, image);
    expect(files.smallPath, thumbnail);
  });

  test("an owned picture whose thumbnail alone arrived is drawn large from it", () async {
    final thumbnail = await write(ocptOwnedImageThumbnailPathOf(owned));

    final files = read(owned);

    expect(files.isImageOnDevice, isFalse);
    expect(files.largePath, thumbnail);
    expect(files.smallPath, thumbnail);
  });

  test("an owned picture whose thumbnail is missing is drawn small from its image", () async {
    final image = await write(owned);

    expect(read(owned).smallPath, image);
  });

  test(
    "a picture with no file yet is drawn from neither, and reads anew once it arrives",
    () async {
      final before = read(owned);

      expect(before.largePath, isNull);
      expect(before.smallPath, isNull);

      await write(owned);

      expect(read(owned), isNot(before));
    },
  );

  test("a referenced picture keeps its own path and has no thumbnail", () async {
    final path = p.join(directory.path, "drawing.png");
    await File(path).writeAsBytes([1]);

    final files = read(path);

    expect(files.imagePath, path);
    expect(files.thumbnailPath, isNull);
    expect(files.largePath, path);
    expect(files.smallPath, path);
  });
}
