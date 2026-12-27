// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_image_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';

import '../../../on_set_photo_test_doubles.dart';

/// Build a picture [width] by [height] pixels of seeded random noise, which compresses badly.
img.Image _noise(int width, int height, {int channels = 3}) {
  final random = math.Random(1);
  final image = img.Image(width: width, height: height, numChannels: channels);
  for (final pixel in image) {
    pixel.setRgba(random.nextInt(256), random.nextInt(256), random.nextInt(256), 255);
  }

  return image;
}

/// Encode [source] as a picture of the kind [spec] sizes.
OcptEncodedImage? _encode(
  Uint8List source, {
  OcptOwnedImageSpec spec = OcptOwnedImageSpec.storyboardPanelImage,
  bool alreadyReduced = false,
}) => ocptEncodeOwnedImage(source, alreadyReduced: alreadyReduced, spec: spec);

/// Build an indexed PNG of black lines one pixel wide, one every 48 columns, on a background that
/// is white, or transparent over black when [isTransparent].
Uint8List _indexedLines({required bool isTransparent}) {
  final palette = img.PaletteUint8(2, 4)
    ..setRgba(0, 0, 0, 0, 255)
    ..setRgba(1, 255, 255, 255, 255);
  if (isTransparent) {
    palette.setRgba(1, 0, 0, 0, 0);
  }
  final image = img.Image(width: 6144, height: 48, palette: palette);
  for (final pixel in image) {
    pixel.index = pixel.x % 48 == 0 ? 0 : 1;
  }

  return img.encodePng(image);
}

/// Build a PNG of one bit per pixel, as a black and white scan is, holding black lines one pixel
/// wide, one every 48 columns, on white.
Uint8List _oneBitLines() {
  final image = img.Image(width: 6144, height: 48, format: img.Format.uint1, numChannels: 1);
  for (final pixel in image) {
    pixel.r = pixel.x % 48 == 0 ? 0 : 1;
  }

  return img.encodePng(image);
}

/// Expect the top left corner of the JPEG [bytes] to be white.
void _expectWhiteCorner(Uint8List bytes) {
  final corner = img.decodeJpg(bytes)!.getPixel(0, 0);
  expect([corner.r, corner.g, corner.b], everyElement(greaterThan(250)));
}

/// Build a spec of pictures of 600 pixels which may not weigh more than [maxBytes].
OcptOwnedImageSpec _cappedSpec(int maxBytes, {int quality = 85}) => OcptOwnedImageSpec(
  longSide: 600,
  quality: quality,
  thumbnailLongSide: 64,
  thumbnailQuality: 75,
  maxBytes: maxBytes,
);

/// Run the tests of the encoder that reduces a picture to an owned image.
void main() {
  test('a large picture is cut to 2048 pixels on its long side and a 320 pixel thumbnail', () {
    final big = testJpegBytes(width: 3000, height: 2000);

    final encoded = ocptEncodeOwnedImage(
      big,
      alreadyReduced: false,
      spec: OcptOwnedImageSpec.onSetPhoto,
    )!;

    final image = img.decodeJpg(encoded.imageBytes)!;
    expect(image.width, OcptOwnedImageSpec.onSetPhoto.longSide);
    expect(image.height, closeTo(1365, 1));
    final thumbnail = img.decodeJpg(encoded.thumbnailBytes)!;
    expect(thumbnail.width, OcptOwnedImageSpec.onSetPhoto.thumbnailLongSide);
    expect(ocptIsJpeg(encoded.imageBytes), isTrue);
    expect(ocptIsJpeg(encoded.thumbnailBytes), isTrue);
  });

  test('the digests and the size describe the bytes', () {
    final encoded = ocptEncodeOwnedImage(
      testJpegBytes(),
      alreadyReduced: true,
      spec: OcptOwnedImageSpec.onSetPhoto,
    )!;

    expect(encoded.contentDigest, sha256.convert(encoded.imageBytes).toString());
    expect(encoded.thumbnailDigest, sha256.convert(encoded.thumbnailBytes).toString());
    expect(encoded.byteLength, encoded.imageBytes.length);
  });

  test('a JPEG the platform already reduced keeps its bytes', () {
    final source = testJpegBytes();

    final encoded = ocptEncodeOwnedImage(
      source,
      alreadyReduced: true,
      spec: OcptOwnedImageSpec.onSetPhoto,
    )!;

    expect(encoded.imageBytes, source);
  });

  test('a PNG is re-encoded as a JPEG', () {
    final encoded = ocptEncodeOwnedImage(
      testPngBytes(),
      alreadyReduced: false,
      spec: OcptOwnedImageSpec.onSetPhoto,
    )!;

    expect(ocptIsJpeg(encoded.imageBytes), isTrue);
  });

  test('bytes that are not a picture are refused', () {
    expect(
      ocptEncodeOwnedImage(
        Uint8List.fromList([1, 2, 3]),
        alreadyReduced: false,
        spec: OcptOwnedImageSpec.onSetPhoto,
      ),
      isNull,
    );
  });

  group('transparency', () {
    /// The sources holding a transparent black corner and an opaque red dot, by their sort.
    Map<String, Uint8List> sources() {
      final rgba = img.Image(width: 40, height: 30, numChannels: 4)
        ..setPixelRgba(20, 15, 255, 0, 0, 255);
      final palette = img.PaletteUint8(2, 4)
        ..setRgba(0, 0, 0, 0, 0)
        ..setRgba(1, 255, 0, 0, 255);
      final indexed = img.Image(width: 40, height: 30, palette: palette)..setPixelIndex(20, 15, 1);
      final greyAlpha = img.Image(width: 40, height: 30, numChannels: 2);
      greyAlpha.getPixel(20, 15)
        ..r = 80
        ..a = 255;

      return {
        'RGBA': img.encodePng(rgba),
        'palette': img.encodePng(indexed),
        'grey and alpha': img.encodePng(greyAlpha),
      };
    }

    for (final sort in ['RGBA', 'palette', 'grey and alpha']) {
      test('a transparent $sort PNG is laid on white, in the image and the thumbnail', () {
        final encoded = _encode(sources()[sort]!)!;

        _expectWhiteCorner(encoded.imageBytes);
        _expectWhiteCorner(encoded.thumbnailBytes);
      });
    }

    test('a half transparent pixel is mixed with white', () {
      final image = img.Image(width: 16, height: 16, numChannels: 4);
      img.fill(image, color: img.ColorRgba8(0, 0, 0, 128));

      final encoded = _encode(img.encodePng(image))!;

      expect(img.decodeJpg(encoded.imageBytes)!.getPixel(8, 8).r, closeTo(127, 3));
    });

    test('the thumbnail mixes a half transparent pixel with white only once', () {
      final image = img.Image(width: 16, height: 16, numChannels: 4);
      img.fill(image, color: img.ColorRgba8(0, 0, 0, 128));

      final encoded = _encode(img.encodePng(image))!;

      expect(img.decodeJpg(encoded.thumbnailBytes)!.getPixel(8, 8).r, closeTo(127, 3));
    });

    test('a reduced picture does not take the colour hidden under its transparency', () {
      final image = img.Image(width: 1200, height: 1200, numChannels: 4);
      for (final pixel in image) {
        if (pixel.x.isEven) {
          pixel.setRgba(255, 255, 255, 255);
        }
      }

      final encoded = _encode(img.encodePng(image), spec: _cappedSpec(2 * 1024 * 1024))!;

      _expectWhiteCorner(encoded.imageBytes);
    });

    test('a grey picture with an opaque alpha stays grey', () {
      final image = img.Image(width: 16, height: 16, numChannels: 2);
      for (final pixel in image) {
        pixel
          ..r = 80
          ..a = 255;
      }

      final pixel = img.decodeJpg(_encode(img.encodePng(image))!.imageBytes)!.getPixel(8, 8);

      expect([pixel.r, pixel.g, pixel.b], everyElement(closeTo(80, 3)));
    });
  });

  group('indexed colours', () {
    const specs = {
      'on-set photo': OcptOwnedImageSpec.onSetPhoto,
      'storyboard panel image': OcptOwnedImageSpec.storyboardPanelImage,
      'floor plan underlay': OcptOwnedImageSpec.floorPlanUnderlay,
    };
    for (final MapEntry(key: kind, value: spec) in specs.entries) {
      for (final isTransparent in [false, true]) {
        final background = isTransparent ? 'transparent' : 'white';

        test('thin lines on a $background background are smoothed in a $kind', () {
          final source = _indexedLines(isTransparent: isTransparent);

          final image = img.decodeJpg(_encode(source, spec: spec)!.imageBytes)!;

          final row = [for (var x = 0; x < image.width; x++) image.getPixel(x, 8).r];
          expect(image.width, spec.longSide);
          expect(row.reduce(math.min), inInclusiveRange(90, 200));
          expect(row.reduce(math.max), greaterThan(245));
        });
      }
    }
  });

  test('a grey picture of one channel stays grey, in the image and the thumbnail', () {
    final image = img.Image(width: 16, height: 16, numChannels: 1);
    for (final pixel in image) {
      pixel.r = 80;
    }

    final encoded = _encode(img.encodePng(image))!;

    for (final bytes in [encoded.imageBytes, encoded.thumbnailBytes]) {
      final pixel = img.decodeJpg(bytes)!.getPixel(8, 8);
      expect([pixel.r, pixel.g, pixel.b], everyElement(closeTo(80, 3)));
    }
  });

  group('one bit per channel', () {
    for (final MapEntry(key: kind, value: spec) in {
      'on-set photo': OcptOwnedImageSpec.onSetPhoto,
      'storyboard panel image': OcptOwnedImageSpec.storyboardPanelImage,
      'floor plan underlay': OcptOwnedImageSpec.floorPlanUnderlay,
    }.entries) {
      test('thin lines are smoothed in a $kind, which stays black and white', () {
        final image = img.decodeJpg(_encode(_oneBitLines(), spec: spec)!.imageBytes)!;

        final row = [for (var x = 0; x < image.width; x++) image.getPixel(x, 8).r];
        expect(image.width, spec.longSide);
        expect(row.reduce(math.min), inInclusiveRange(90, 200));
        expect(row.reduce(math.max), greaterThan(245));
        final ground = image.getPixel(8, 8);
        expect([ground.r, ground.g, ground.b], everyElement(greaterThan(245)));
      });
    }
  });

  test('an on-set photo of an opaque picture is the reduction it has always been', () {
    final source = img.encodePng(_noise(2500, 900, channels: 4));
    final reduced = img.copyResize(
      img.decodePng(source)!,
      width: 2048,
      interpolation: img.Interpolation.average,
    );
    final thumbnail = img.copyResize(reduced, width: 320, interpolation: img.Interpolation.average);

    final encoded = _encode(source, spec: OcptOwnedImageSpec.onSetPhoto)!;

    expect(encoded.imageBytes, img.encodeJpg(reduced, quality: 60));
    expect(encoded.thumbnailBytes, img.encodeJpg(thumbnail, quality: 50));
  });

  test('a picture smaller than its kind is not enlarged', () {
    final encoded = _encode(
      testPngBytes(width: 100, height: 80),
      spec: OcptOwnedImageSpec.floorPlanUnderlay,
    )!;

    final image = img.decodeJpg(encoded.imageBytes)!;
    expect([image.width, image.height], [100, 80]);
    expect(img.decodeJpg(encoded.thumbnailBytes)!.width, 100);
  });

  test('noise too heavy for a relay is brought under the cap', () {
    final source = img.encodePng(_noise(3072, 3072), level: 1);

    final encoded = _encode(source, spec: OcptOwnedImageSpec.floorPlanUnderlay)!;

    expect(encoded.byteLength, lessThanOrEqualTo(OcptOwnedImageSpec.floorPlanUnderlay.maxBytes));
  });

  group('over the cap', () {
    final noise = _noise(600, 600);
    final source = img.encodePng(noise);
    int sizeAt(int quality) => img.encodeJpg(noise, quality: quality).length;

    test('the quality drops to 70 first', () {
      final encoded = _encode(source, spec: _cappedSpec(sizeAt(70)))!;

      expect(encoded.imageBytes, img.encodeJpg(noise, quality: 70));
    });

    test('then to 55', () {
      final encoded = _encode(source, spec: _cappedSpec(sizeAt(70) - 1))!;

      expect(encoded.imageBytes, img.encodeJpg(noise, quality: 55));
    });

    test('then the long side loses a quarter until the image fits', () {
      final cap = sizeAt(55) - 1;

      final encoded = _encode(source, spec: _cappedSpec(cap))!;

      expect(encoded.byteLength, lessThanOrEqualTo(cap));
      final image = img.decodeJpg(encoded.imageBytes)!;
      expect([image.width, image.height], [450, 450]);
    });

    test('a kind already under 70 never gains quality', () {
      final encoded = _encode(source, spec: _cappedSpec(sizeAt(60) - 1, quality: 60))!;

      expect(encoded.imageBytes, img.encodeJpg(noise, quality: 55));
    });

    test('a cap nothing fits under refuses the picture', () {
      expect(_encode(source, spec: _cappedSpec(10)), isNull);
    });

    test('a JPEG the platform already reduced is encoded again', () {
      final jpeg = img.encodeJpg(noise, quality: 95);
      final cap = jpeg.length - 1;

      final encoded = _encode(jpeg, spec: _cappedSpec(cap), alreadyReduced: true)!;

      expect(encoded.byteLength, lessThanOrEqualTo(cap));
    });
  });

  test('the same picture gives the same digests twice', () {
    final source = img.encodePng(_noise(700, 500, channels: 4));

    expect(_encode(source), _encode(source));
  });

  test('the isolate answers the same as the function', () async {
    final source = testJpegBytes(width: 400, height: 300);

    final viaIsolate = await const OcptOwnedImageEncoder().encode(
      source,
      alreadyReduced: false,
      spec: OcptOwnedImageSpec.onSetPhoto,
    );

    expect(
      viaIsolate,
      ocptEncodeOwnedImage(source, alreadyReduced: false, spec: OcptOwnedImageSpec.onSetPhoto),
    );
  });
}
