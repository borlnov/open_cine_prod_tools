// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_picker.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo_pick.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';

/// Build the bytes of a small JPEG picture, [width] by [height] pixels, filled with one colour.
Uint8List testJpegBytes({int width = 64, int height = 48, int red = 200, int green = 30}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(red, green, 90));

  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

/// Build the bytes of a small PNG picture, which is not a JPEG.
Uint8List testPngBytes({int width = 32, int height = 32}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(10, 120, 200));

  return Uint8List.fromList(img.encodePng(image));
}

/// Encode [source] as an on-set photo, synchronously, or fail the test with null.
OcptEncodedImage? testEncodedPhoto({Uint8List? source}) => ocptEncodeOwnedImage(
  source ?? testJpegBytes(),
  alreadyReduced: true,
  spec: OcptOwnedImageSpec.onSetPhoto,
);

/// A picker answering what a test says, and remembering what it was asked.
class FakeOnSetPhotoPicker extends OcptOnSetPhotoPicker {
  /// The answer of the next [pick].
  OcptOnSetPhotoPick answer;

  /// The sources asked, in order.
  final List<OcptOnSetPhotoSource> asked = [];

  /// Class constructor, answering a cancellation unless told otherwise.
  FakeOnSetPhotoPicker({this.answer = const OcptOnSetPhotoPick.cancelled()});

  /// Remember [source], and answer [answer].
  @override
  Future<OcptOnSetPhotoPick> pick(OcptOnSetPhotoSource source) async {
    asked.add(source);

    return answer;
  }
}

/// An encoder that runs in the test's own isolate, and may be held back until a test lets it go.
class FakeOwnedImageEncoder extends OcptOwnedImageEncoder {
  /// When not null, [encode] waits for it to complete before answering.
  Completer<void>? gate;

  /// Class constructor
  FakeOwnedImageEncoder({this.gate});

  /// Encode [source] in place, once the gate lets it.
  @override
  Future<OcptEncodedImage?> encode(
    Uint8List source, {
    required bool alreadyReduced,
    required OcptOwnedImageSpec spec,
  }) async {
    await gate?.future;

    return ocptEncodeOwnedImage(source, alreadyReduced: alreadyReduced, spec: spec);
  }
}

/// Pump [tester] until [condition] holds, letting the real event loop run between two pumps: an
/// import encodes and writes files, which the fake clock does not wait for.
Future<void> testPumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; !condition(); attempt++) {
    if (attempt == 250) {
      fail("the awaited condition never held");
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}
