// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';

/// Run the tests of the sizes of the images the app owns.
void main() {
  /// List the values of [spec], in the order of its constructor.
  List<int> valuesOf(OcptOwnedImageSpec spec) => [
    spec.longSide,
    spec.quality,
    spec.thumbnailLongSide,
    spec.thumbnailQuality,
    spec.maxBytes,
  ];

  test('each kind of image has its own size, all under the cap of a relay', () {
    expect(valuesOf(OcptOwnedImageSpec.onSetPhoto), [2048, 60, 320, 50, 2 * 1024 * 1024]);
    expect(valuesOf(OcptOwnedImageSpec.storyboardPanelImage), [2048, 85, 640, 75, 2 * 1024 * 1024]);
    expect(valuesOf(OcptOwnedImageSpec.floorPlanUnderlay), [3072, 85, 640, 75, 2 * 1024 * 1024]);
    expect(valuesOf(OcptOwnedImageSpec.resourcePhoto), [2048, 80, 640, 75, 2 * 1024 * 1024]);
  });
}
