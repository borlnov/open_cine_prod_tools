// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

// Measure how long a gesture of the on-set mode takes to reach another device, with and without
// the push at once. It is a test file so that it runs on the Flutter test runtime (the project
// database needs it), but it lives here and not under `test/` because it measures instead of
// asserting, and takes a minute: it is not part of the suite.
//
// Run it from the repository root:
//
//     flutter test tool/measure_on_set_latency.dart
//
// Two devices sync through a real relay (`packages/ocpt_sync_relay`) served on the loopback
// interface, each running a real sync session over the real HTTP and WebSocket transport. The
// clock starts when the sender writes and stops when the receiver's session announces it applied
// the row.

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';

import '../test/managers/sync/services/ocpt_on_set_latency_test_doubles.dart';

/// How many gestures are measured when pushed at once.
const _pushedRuns = 12;

/// How many gestures are measured when left to the debounce of the session.
const _debouncedRuns = 4;

/// Describe [samples] by their smallest, median and largest value, in milliseconds.
String _describe(List<Duration> samples) {
  final sorted = [...samples]..sort();
  final median = sorted[sorted.length ~/ 2];

  return 'min ${sorted.first.inMilliseconds} ms, median ${median.inMilliseconds} ms, '
      'max ${sorted.last.inMilliseconds} ms over ${sorted.length} runs';
}

/// Measure the gestures and print the figures.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  test('latency of an on-set gesture to another device', () async {
    final rig = await OcptOnSetLatencyRig.start();
    addTearDown(rig.close);

    const shots = [OcptOnSetLatencyRig.firstShotId, OcptOnSetLatencyRig.secondShotId];
    for (final isPushedAtOnce in [true, false]) {
      final runs = isPushedAtOnce ? _pushedRuns : _debouncedRuns;
      final designations = <Duration>[];
      final takes = <Duration>[];
      for (var run = 0; run < runs; run++) {
        designations.add(
          await rig.measureDesignation(shots[run % 2], isPushedAtOnce: isPushedAtOnce),
        );
        takes.add(await rig.measureTake(shots.first, isPushedAtOnce: isPushedAtOnce));
      }

      final label = isPushedAtOnce ? 'pushed at once' : 'debounced (2 s)';
      // The figures are this file's output.
      // ignore: avoid_print
      print('designation, $label: ${_describe(designations)}');
      // The figures are this file's output.
      // ignore: avoid_print
      print('new take, $label: ${_describe(takes)}');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
