// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_timers.dart';

/// Run the tests of the holder of the takes being timed.
void main() {
  final start = DateTime.utc(2099, 3, 1, 9);

  test("a take is timed from the first start, and starting it again changes nothing", () {
    final timers = OcptTakeTimers()
      ..start("take-1", start)
      ..start("take-1", start.add(const Duration(seconds: 30)));

    expect(timers.startedAtOf("take-1"), start);
    expect(timers.startedAtOf("take-2"), isNull);
  });

  test("stopping a take gives the instant it started and forgets it", () {
    final timers = OcptTakeTimers()..start("take-1", start);

    expect(timers.stop("take-1"), start);
    expect(timers.startedAtOf("take-1"), isNull);
    expect(timers.stop("take-1"), isNull);
  });

  test("the snapshot is a copy, and clearing forgets every take", () {
    final timers = OcptTakeTimers()
      ..start("take-1", start)
      ..start("take-2", start);
    final snapshot = timers.snapshot;

    timers.clear();

    expect(snapshot.keys, containsAll(["take-1", "take-2"]));
    expect(timers.snapshot, isEmpty);
  });
}
