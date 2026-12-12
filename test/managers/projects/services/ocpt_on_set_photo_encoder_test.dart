// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_encoder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_image_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_spec.dart';

import '../../../on_set_photo_test_doubles.dart';

/// Run the tests of the encoder that reduces a picture to an on-set photo.
void main() {
  test('a large picture is cut to 2048 pixels on its long side and a 320 pixel thumbnail', () {
    final big = testJpegBytes(width: 3000, height: 2000);

    final encoded = ocptEncodeOnSetPhoto(big, alreadyReduced: false)!;

    final image = img.decodeJpg(encoded.imageBytes)!;
    expect(image.width, ocptOnSetPhotoLongSide);
    expect(image.height, closeTo(1365, 1));
    final thumbnail = img.decodeJpg(encoded.thumbnailBytes)!;
    expect(thumbnail.width, ocptOnSetPhotoThumbnailLongSide);
    expect(ocptIsJpeg(encoded.imageBytes), isTrue);
    expect(ocptIsJpeg(encoded.thumbnailBytes), isTrue);
  });

  test('the digests and the size describe the bytes', () {
    final encoded = ocptEncodeOnSetPhoto(testJpegBytes(), alreadyReduced: true)!;

    expect(encoded.contentDigest, sha256.convert(encoded.imageBytes).toString());
    expect(encoded.thumbnailDigest, sha256.convert(encoded.thumbnailBytes).toString());
    expect(encoded.byteLength, encoded.imageBytes.length);
  });

  test('a JPEG the platform already reduced keeps its bytes', () {
    final source = testJpegBytes();

    final encoded = ocptEncodeOnSetPhoto(source, alreadyReduced: true)!;

    expect(encoded.imageBytes, source);
  });

  test('a PNG is re-encoded as a JPEG', () {
    final encoded = ocptEncodeOnSetPhoto(testPngBytes(), alreadyReduced: false)!;

    expect(ocptIsJpeg(encoded.imageBytes), isTrue);
  });

  test('bytes that are not a picture are refused', () {
    expect(ocptEncodeOnSetPhoto(Uint8List.fromList([1, 2, 3]), alreadyReduced: false), isNull);
  });

  test('the isolate answers the same as the function', () async {
    final source = testJpegBytes(width: 400, height: 300);

    final viaIsolate = await const OcptOnSetPhotoEncoder().encode(source, alreadyReduced: false);

    expect(viaIsolate, ocptEncodeOnSetPhoto(source, alreadyReduced: false));
  });
}
