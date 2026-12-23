// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';

import 'ocpt_on_set_latency_test_doubles.dart';

/// Run the check that a gesture pushed at once reaches the other device before the debounce of
/// the session could have pushed it.
///
/// The figures themselves are measured by `tool/measure_on_set_latency.dart`, which repeats the
/// run; this test only asserts a bound generous enough never to flake (a local round trip takes a
/// few tens of milliseconds) and still shorter than the 2 s debounce, so that it fails when the
/// push at once stops working.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  test('a gesture pushed at once is applied by the other device within two seconds', () async {
    final rig = await OcptOnSetLatencyRig.start();
    addTearDown(rig.close);

    final elapsed = await rig.measureDesignation(
      OcptOnSetLatencyRig.firstShotId,
      isPushedAtOnce: true,
    );

    expect(elapsed, lessThan(const Duration(seconds: 2)));
  });
}
