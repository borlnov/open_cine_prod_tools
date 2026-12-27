// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_asset_arrivals_throttle.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// Run the tests of [OcptAssetArrivalsThrottle].
void main() {
  const image = OcptAssetKind.storyboardPanelImage;
  const plan = OcptAssetKind.floorPlanUnderlay;

  testWidgets('a burst is told at most once a second, and its last file is told', (tester) async {
    final throttle = OcptAssetArrivalsThrottle();
    final told = <Set<OcptAssetKind>>[];
    final subscription = throttle.stream.listen(told.add);

    for (var i = 0; i < 49; i++) {
      throttle.add(image);
      await tester.pump(const Duration(milliseconds: 50));
    }
    throttle.add(plan);
    await tester.pump(const Duration(milliseconds: 5));

    // The burst lasted about 2.5 s: one announcement at its start, then one a second.
    expect(told, hasLength(3));
    await tester.pump(const Duration(seconds: 1));
    expect(told, hasLength(4));
    expect(told.last, contains(plan));
    await tester.pump(const Duration(seconds: 5));
    expect(told, hasLength(4));

    unawaited(subscription.cancel());
    unawaited(throttle.dispose());
  });

  testWidgets('a lone file is told at once, and a flush tells what waits', (tester) async {
    final throttle = OcptAssetArrivalsThrottle();
    final told = <Set<OcptAssetKind>>[];
    final subscription = throttle.stream.listen(told.add);

    throttle.add(image);
    await tester.pump();
    expect(told, [
      {image},
    ]);

    throttle
      ..add(plan)
      ..flush();
    await tester.pump();
    expect(told.last, {plan});

    unawaited(subscription.cancel());
    unawaited(throttle.dispose());
  });
}
