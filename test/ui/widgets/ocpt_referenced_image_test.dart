// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_referenced_image.dart';

import '../../on_set_photo_test_doubles.dart';

/// Run the tests of the image drawn from the first file this device has.
void main() {
  late Directory folder;
  late String thumbnail;
  late String image;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('ocpt_referenced_image_test_');
    thumbnail = '${folder.path}/a.thumb.jpg';
    image = '${folder.path}/a.jpg';
    imageCache
      ..clear()
      ..clearLiveImages();
  });

  tearDown(() => folder.deleteSync(recursive: true));

  Widget picture(int revision) => Directionality(
    textDirection: TextDirection.ltr,
    child: OcptReferencedImage(
      path: thumbnail,
      otherPath: image,
      revision: revision,
      fallbackBuilder: (context) => const Text('none'),
    ),
  );

  /// Draw at [revision], in real time so that a file is read and decoded, then draw the outcome.
  Future<void> draw(WidgetTester tester, {int revision = 0}) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(picture(revision));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
  }

  String? drawnPath(WidgetTester tester) {
    final images = tester.widgetList<Image>(find.byType(Image));
    return images.isEmpty ? null : (images.single.image as FileImage).file.path;
  }

  testWidgets('draws the thumbnail rather than the image, else the image', (tester) async {
    File(image).writeAsBytesSync(testJpegBytes());
    await draw(tester);
    expect(drawnPath(tester), image);

    File(thumbnail).writeAsBytesSync(testJpegBytes());
    await draw(tester, revision: 1);

    expect(drawnPath(tester), thumbnail);
  });

  testWidgets('draws a file that arrives at a path already given', (tester) async {
    await draw(tester);
    expect(find.text('none'), findsOneWidget);

    File(thumbnail).writeAsBytesSync(testJpegBytes());
    await draw(tester);
    expect(find.text('none'), findsOneWidget, reason: 'nothing said a file arrived');

    await draw(tester, revision: 1);

    expect(find.text('none'), findsNothing);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });

  testWidgets('reads again a file that could not be drawn', (tester) async {
    File(thumbnail).writeAsBytesSync([1, 2, 3]);
    await draw(tester);
    expect(find.text('none'), findsOneWidget);

    File(thumbnail).writeAsBytesSync(testJpegBytes());
    await draw(tester, revision: 1);

    expect(find.text('none'), findsNothing);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });
}
