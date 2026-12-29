// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';
import 'package:path/path.dart' as p;

/// Run the tests of which file of an owned storyboard image is drawn.
void main() {
  late Directory directory;

  late String projectFilePath;

  final owned = ocptOwnedImageRelativePath(assetId: "asset-1", contentDigest: "0123456789abcdef");

  setUp(() {
    directory = Directory.systemTemp.createTempSync("ocpt_storyboard_picture_test_");
    projectFilePath = p.join(directory.path, "movie.ocpt");
  });

  tearDown(() => directory.deleteSync(recursive: true));

  /// Write a file at [path], relative to the project, and return where it is.
  String write(String path) {
    final file = File(ocptAssetLocalPathOf(projectFilePath, path));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([1]);

    return file.path;
  }

  /// Mount the picture of the owned asset, small when [isSmall], and return the path it draws.
  Future<String?> drawnPath(WidgetTester tester, {required bool isSmall}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OcptStoryboardPicture(
          panel: OcptStoryboardPanel(
            id: "panel",
            shotId: "shot",
            sortKey: "a",
            imageAssetId: "asset-1",
            imageFiles: OcptAssetImageFiles.read(
              projectFilePath: projectFilePath,
              path: owned,
              imagePath: ocptAssetLocalPathOf(projectFilePath, owned),
            ),
            comment: "",
            annotations: const [],
          ),
          aspectRatio: 16 / 9,
          isSmall: isSmall,
          fallbackBuilder: (context) => const SizedBox.shrink(),
        ),
      ),
    );

    return tester.widget<OcptReferencedImage>(find.byType(OcptReferencedImage)).path;
  }

  testWidgets("a small frame draws the thumbnail, a large one the image", (tester) async {
    final image = write(owned);
    final thumbnail = write(ocptOwnedImageThumbnailPathOf(owned));

    expect(await drawnPath(tester, isSmall: true), thumbnail);
    expect(await drawnPath(tester, isSmall: false), image);
  });

  testWidgets("a large frame draws the thumbnail while the image is not there", (tester) async {
    final thumbnail = write(ocptOwnedImageThumbnailPathOf(owned));

    expect(await drawnPath(tester, isSmall: false), thumbnail);
  });
}
