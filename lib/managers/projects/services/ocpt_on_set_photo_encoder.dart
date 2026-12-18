// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:image/image.dart' as img;
import 'package:open_cine_prod_tools/models/rules/ocpt_image_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_photo_spec.dart';

/// The two JPEG files of an on-set photo, ready to be written, with what names them.
class OcptOnSetEncodedPhoto extends Equatable {
  /// The bytes of the image, a JPEG of at most [ocptOnSetPhotoLongSide] pixels on its long side.
  final Uint8List imageBytes;

  /// The bytes of the thumbnail, a JPEG of at most [ocptOnSetPhotoThumbnailLongSide] pixels.
  final Uint8List thumbnailBytes;

  /// The SHA-256 of [imageBytes], as lowercase hex.
  final String contentDigest;

  /// The SHA-256 of [thumbnailBytes], as lowercase hex.
  final String thumbnailDigest;

  /// Get the size of the image file in bytes.
  int get byteLength => imageBytes.length;

  /// Class constructor
  const OcptOnSetEncodedPhoto({
    required this.imageBytes,
    required this.thumbnailBytes,
    required this.contentDigest,
    required this.thumbnailDigest,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [contentDigest, thumbnailDigest];
}

/// Reduce a picture to the image and the thumbnail of an on-set photo, off the UI thread.
///
/// A picture the platform picker already reduced at capture (`alreadyReduced`) keeps its bytes when
/// they are a JPEG at the right size and carry no rotation to bake in; any other picture is
/// decoded, rotated upright, resized so its long side is [ocptOnSetPhotoLongSide] and encoded as a
/// JPEG of quality [ocptOnSetPhotoQuality]. The thumbnail is made from that reduced image. What is
/// written must be a JPEG: Linux and Windows display no HEIC, so whatever does not come out as one
/// is refused.
class OcptOnSetPhotoEncoder {
  /// Class constructor
  const OcptOnSetPhotoEncoder();

  /// Encode [source], or answer null when it is not a picture, or does not come out as a JPEG.
  Future<OcptOnSetEncodedPhoto?> encode(Uint8List source, {required bool alreadyReduced}) async {
    OcptOnSetEncodedPhoto? encoded;
    try {
      encoded = await Isolate.run(
        () => ocptEncodeOnSetPhoto(source, alreadyReduced: alreadyReduced),
      );
    } catch (_) {
      encoded = null;
    }

    return encoded;
  }
}

/// Encode [source] into the two files of an on-set photo (see [OcptOnSetPhotoEncoder]), or answer
/// null when it cannot be decoded or does not come out as a JPEG. Synchronous and free of any
/// platform channel, so an isolate may run it.
OcptOnSetEncodedPhoto? ocptEncodeOnSetPhoto(Uint8List source, {required bool alreadyReduced}) {
  final decoded = _decodeOrNull(source);
  if (decoded == null) {
    return null;
  }

  final orientation = decoded.exif.imageIfd.orientation;
  final isRotated = orientation != null && orientation != 1;
  final longSide = math.max(decoded.width, decoded.height);
  final isKept =
      alreadyReduced && ocptIsJpeg(source) && !isRotated && longSide <= ocptOnSetPhotoLongSide;

  final upright = isRotated ? img.bakeOrientation(decoded) : decoded;
  final reduced = _fitted(upright, ocptOnSetPhotoLongSide);
  final imageBytes = isKept
      ? source
      : Uint8List.fromList(img.encodeJpg(reduced, quality: ocptOnSetPhotoQuality));
  final thumbnailBytes = Uint8List.fromList(
    img.encodeJpg(
      _fitted(reduced, ocptOnSetPhotoThumbnailLongSide),
      quality: ocptOnSetPhotoThumbnailQuality,
    ),
  );
  if (!ocptIsJpeg(imageBytes) || !ocptIsJpeg(thumbnailBytes)) {
    return null;
  }

  return OcptOnSetEncodedPhoto(
    imageBytes: imageBytes,
    thumbnailBytes: thumbnailBytes,
    contentDigest: sha256.convert(imageBytes).toString(),
    thumbnailDigest: sha256.convert(thumbnailBytes).toString(),
  );
}

/// Get [image] scaled down, keeping its proportions, so that its long side is at most [longSide];
/// a smaller image is returned as it is.
img.Image _fitted(img.Image image, int longSide) {
  if (math.max(image.width, image.height) <= longSide) {
    return image;
  }

  return image.width >= image.height
      ? img.copyResize(image, width: longSide, interpolation: img.Interpolation.average)
      : img.copyResize(image, height: longSide, interpolation: img.Interpolation.average);
}

/// Decode [source] as a picture, or answer null when it is none: a decoder may throw on bytes that
/// only look like a format.
img.Image? _decodeOrNull(Uint8List source) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(source);
  } catch (_) {
    decoded = null;
  }

  return decoded;
}
