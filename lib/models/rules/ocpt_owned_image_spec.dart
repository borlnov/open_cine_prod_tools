// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// The most an image the app owns may weigh, in bytes: 2 MiB, which every relay accepts for one
/// file by default, an older one included.
const _ocptOwnedImageMaxBytes = 2 * 1024 * 1024;

/// How one kind of image the app owns is reduced: the size and the quality of its image and of its
/// thumbnail, and the most the image may weigh.
class OcptOwnedImageSpec extends Equatable {
  /// The sizes of an on-set photo: small and legible at the zoom, not beautiful. A detail (a label,
  /// a cuff button) is read by enlarging the photo, so what counts is the number of pixels, paid
  /// for with a strong compression.
  static const onSetPhoto = OcptOwnedImageSpec(
    longSide: 2048,
    quality: 60,
    thumbnailLongSide: 320,
    thumbnailQuality: 50,
    maxBytes: _ocptOwnedImageMaxBytes,
  );

  /// The sizes of the image of a storyboard panel: a drawing, whose lines a strong compression
  /// would smear.
  static const storyboardPanelImage = OcptOwnedImageSpec(
    longSide: 2048,
    quality: 85,
    thumbnailLongSide: 640,
    thumbnailQuality: 75,
    maxBytes: _ocptOwnedImageMaxBytes,
  );

  /// The sizes of the underlay of a floor plan: a plan, whose small writing has to stay legible
  /// when zoomed in.
  static const floorPlanUnderlay = OcptOwnedImageSpec(
    longSide: 3072,
    quality: 85,
    thumbnailLongSide: 640,
    thumbnailQuality: 75,
    maxBytes: _ocptOwnedImageMaxBytes,
  );

  /// The sizes of a photo of the resources (a person, a location, an element): a portrait or a
  /// scouting view, read at the size of a screen.
  static const resourcePhoto = OcptOwnedImageSpec(
    longSide: 2048,
    quality: 80,
    thumbnailLongSide: 640,
    thumbnailQuality: 75,
    maxBytes: _ocptOwnedImageMaxBytes,
  );

  /// The length, in pixels, the long side of the image is brought down to.
  final int longSide;

  /// The JPEG quality, from 0 to 100, of the image.
  final int quality;

  /// The length, in pixels, the long side of the thumbnail is brought down to.
  final int thumbnailLongSide;

  /// The JPEG quality, from 0 to 100, of the thumbnail.
  final int thumbnailQuality;

  /// The most the image may weigh, in bytes.
  final int maxBytes;

  /// Class constructor
  const OcptOwnedImageSpec({
    required this.longSide,
    required this.quality,
    required this.thumbnailLongSide,
    required this.thumbnailQuality,
    required this.maxBytes,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [longSide, quality, thumbnailLongSide, thumbnailQuality, maxBytes];
}
