// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_fetch_ahead.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// Run the tests of [ocptIsAssetFetchedAhead].
void main() {
  test('only the storyboard images and floor plan underlays are fetched ahead', () {
    expect(OcptAssetKind.values.where(ocptIsAssetFetchedAhead).toSet(), {
      OcptAssetKind.storyboardPanelImage,
      OcptAssetKind.floorPlanUnderlay,
    });
  });
}
