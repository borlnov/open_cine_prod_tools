// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:image/image.dart' as img;
import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_image_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';

/// The qualities tried, in turn, on an image too heavy at the quality of its kind.
const _ocptFallbackQualities = [70, 55];

/// What the long side of an image too heavy at its lowest quality keeps at each step.
const _ocptShrinkFactor = 0.75;

/// The two JPEG files of an owned image, ready to be written, with what names them.
class OcptEncodedImage extends Equatable {
  /// The bytes of the image, a JPEG of at most [OcptOwnedImageSpec.longSide] pixels on its long
  /// side.
  final Uint8List imageBytes;

  /// The bytes of the thumbnail, a JPEG of at most [OcptOwnedImageSpec.thumbnailLongSide] pixels.
  final Uint8List thumbnailBytes;

  /// The SHA-256 of [imageBytes], as lowercase hex.
  final String contentDigest;

  /// The SHA-256 of [thumbnailBytes], as lowercase hex.
  final String thumbnailDigest;

  /// Get the size of the image file in bytes.
  int get byteLength => imageBytes.length;

  /// Class constructor
  const OcptEncodedImage({
    required this.imageBytes,
    required this.thumbnailBytes,
    required this.contentDigest,
    required this.thumbnailDigest,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [contentDigest, thumbnailDigest];
}

/// Reduce a picture to the image and the thumbnail of an owned image, as its [OcptOwnedImageSpec]
/// sizes them, off the UI thread.
///
/// A picture the platform picker already reduced at capture (`alreadyReduced`) keeps its bytes when
/// they are a JPEG at the right size, under the cap, and carry no rotation to bake in; any other
/// picture is decoded, given eight bits of true colour if it is indexed or has fewer, rotated
/// upright, laid on white where it is transparent, resized so its long side is at most
/// [OcptOwnedImageSpec.longSide] and encoded as a JPEG. An image heavier than
/// [OcptOwnedImageSpec.maxBytes] loses quality, then pixels, until it fits. The thumbnail is made
/// from that reduced image. What is written must be a JPEG: Linux and Windows display no HEIC, so
/// whatever does not come out as one is refused.
///
/// The same source gives the same bytes, so two devices reducing one file name it alike.
class OcptOwnedImageEncoder {
  /// Class constructor
  const OcptOwnedImageEncoder();

  /// Read [file], a picture the user picked, and encode it as [encode] does, or answer null when it
  /// cannot be read either.
  Future<OcptEncodedImage?> encodeFile(XFile file, {required OcptOwnedImageSpec spec}) async {
    Uint8List? source;
    try {
      source = await file.readAsBytes();
    } catch (_) {
      source = null;
    }

    return source == null ? null : encode(source, alreadyReduced: false, spec: spec);
  }

  /// Read [file], a picture the user picked to be a photo of the project, and encode it as
  /// [encodeFile] does; a file whose extension is none of [ocptImageFileExtensions] is answered
  /// null and not loaded, whatever the picker let through.
  Future<OcptEncodedImage?> encodePickedPhoto(
    XFile file, {
    required OcptOwnedImageSpec spec,
  }) async {
    final extension = ocptOwnedDocumentExtensionOf(file.name);

    return ocptImageFileExtensions.contains(extension) ? encodeFile(file, spec: spec) : null;
  }

  /// Encode [source] as [spec] sizes it, or answer null when it is not a picture, or does not come
  /// out as a JPEG under the cap.
  Future<OcptEncodedImage?> encode(
    Uint8List source, {
    required bool alreadyReduced,
    required OcptOwnedImageSpec spec,
  }) async {
    OcptEncodedImage? encoded;
    try {
      encoded = await Isolate.run(
        () => ocptEncodeOwnedImage(source, alreadyReduced: alreadyReduced, spec: spec),
      );
    } catch (_) {
      encoded = null;
    }

    return encoded;
  }
}

/// Encode [source] into the two files of an owned image of the kind [spec] sizes (see
/// [OcptOwnedImageEncoder]), or answer null when it cannot be decoded or does not come out as a
/// JPEG under the cap. Synchronous and free of any platform channel, so an isolate may run it.
OcptEncodedImage? ocptEncodeOwnedImage(
  Uint8List source, {
  required bool alreadyReduced,
  required OcptOwnedImageSpec spec,
}) {
  final decoded = _decodeOrNull(source);
  if (decoded == null) {
    return null;
  }

  final orientation = decoded.exif.imageIfd.orientation;
  final isRotated = orientation != null && orientation != 1;
  final longSide = math.max(decoded.width, decoded.height);
  final isKept = alreadyReduced && ocptIsJpeg(source) && !isRotated && longSide <= spec.longSide;

  final direct = _eightBit(decoded);
  final upright = _onWhite(isRotated ? img.bakeOrientation(direct) : direct);
  final fitted = _underCap(upright, spec: spec, kept: isKept ? source : null);
  if (fitted == null) {
    return null;
  }

  final imageBytes = fitted.bytes;
  final thumbnailBytes = Uint8List.fromList(
    img.encodeJpg(_fitted(fitted.image, spec.thumbnailLongSide), quality: spec.thumbnailQuality),
  );
  if (!ocptIsJpeg(imageBytes) || !ocptIsJpeg(thumbnailBytes)) {
    return null;
  }

  return OcptEncodedImage(
    imageBytes: imageBytes,
    thumbnailBytes: thumbnailBytes,
    contentDigest: sha256.convert(imageBytes).toString(),
    thumbnailDigest: sha256.convert(thumbnailBytes).toString(),
  );
}

/// Get the image of [upright] that weighs at most [OcptOwnedImageSpec.maxBytes], with its bytes,
/// or null when none does.
///
/// The [kept] bytes of the source are taken when they fit. Otherwise the image is encoded at the
/// quality of [spec], then at each lower one of [_ocptFallbackQualities], then ever smaller at the
/// last quality tried.
({img.Image image, Uint8List bytes})? _underCap(
  img.Image upright, {
  required OcptOwnedImageSpec spec,
  required Uint8List? kept,
}) {
  var image = _fitted(upright, spec.longSide);
  if (kept != null && kept.length <= spec.maxBytes) {
    return (image: image, bytes: kept);
  }

  final qualities = [spec.quality, ..._ocptFallbackQualities.where((q) => q < spec.quality)];
  for (final quality in qualities) {
    final bytes = img.encodeJpg(image, quality: quality);
    if (bytes.length <= spec.maxBytes) {
      return (image: image, bytes: bytes);
    }
  }

  var longSide = math.max(image.width, image.height);
  while (longSide > 1) {
    longSide = (longSide * _ocptShrinkFactor).floor();
    // Resized from the whole picture each time, so that no reduction is made of a reduction.
    image = _fitted(upright, longSide);
    final bytes = img.encodeJpg(image, quality: qualities.last);
    if (bytes.length <= spec.maxBytes) {
      return (image: image, bytes: bytes);
    }
  }

  return null;
}

/// Get [image] with eight bits for each channel of each of its pixels, and three colour channels
/// where it has one grey one, which a JPEG would take for red alone. A picture with a palette holds
/// places in it, which cannot be mixed, and one with fewer bits has no grey between its values:
/// resizing either drops the thin lines or breaks them up. Any other picture is returned as it is.
img.Image _eightBit(img.Image image) {
  if (!image.hasPalette && image.bitsPerChannel >= 8 && image.numChannels > 1) {
    return image;
  }

  return image.convert(
    format: img.Format.uint8,
    numChannels: image.numChannels == 1 ? 3 : image.numChannels,
  );
}

/// Get [image] as it looks on a white page: a JPEG holds no transparency, and what hides under a
/// transparent pixel, often black, must neither show nor bleed into its neighbours when resized.
/// An opaque picture is returned as it is.
img.Image _onWhite(img.Image image) {
  if (!image.hasAlpha || image.every((pixel) => pixel.a >= pixel.maxChannelValue)) {
    return image;
  }

  final flat = img.Image(width: image.width, height: image.height);
  for (final pixel in image) {
    final alpha = pixel.aNormalized;
    int onWhite(num channel) => ((channel * alpha + 1 - alpha) * 255).round();
    flat.setPixelRgb(
      pixel.x,
      pixel.y,
      onWhite(pixel.rNormalized),
      onWhite(pixel.gNormalized),
      onWhite(pixel.bNormalized),
    );
  }

  return flat;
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
