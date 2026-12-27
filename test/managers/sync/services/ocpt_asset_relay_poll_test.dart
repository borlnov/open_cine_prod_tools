// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_relay_poll.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_relay_answer.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Run the tests of [OcptAssetRelayPoll], on the test's own clock.
void main() {
  /// Let [time] pass, pinging each second, and calling [onSecond] before each ping.
  Future<void> pingFor(
    WidgetTester tester,
    Duration time,
    void Function() ping, {
    void Function(int second)? onSecond,
  }) async {
    for (var second = 0; second < time.inSeconds; second++) {
      onSecond?.call(second);
      ping();
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Create a poll answering [answer], asked every 3 s at most.
  OcptAssetRelayPoll build(Future<OcptAssetRelayAnswer> Function() ask) => OcptAssetRelayPoll(
    ask: ask,
    interval: const Duration(seconds: 3),
    failureDelays: const [Duration(seconds: 2), Duration(seconds: 30)],
  );

  testWidgets('questions that bring nothing are asked less and less often', (tester) async {
    var asked = 0;
    final poll = build(() async {
      asked++;

      return OcptAssetRelayAnswer.nothing;
    });

    await pingFor(tester, const Duration(hours: 1), poll.ping);

    // After 3, 6, 12 s and so on, then every 5 minutes.
    expect(asked, inInclusiveRange(15, 20));
    poll.stop();
  });

  testWidgets('something new brings the shortest interval back', (tester) async {
    var asked = 0;
    final poll = build(() async {
      asked++;

      return OcptAssetRelayAnswer.nothing;
    });
    await pingFor(tester, const Duration(minutes: 30), poll.ping);
    final before = asked;

    poll.reset();
    await pingFor(tester, const Duration(seconds: 5), poll.ping);

    expect(asked, before + 1);
    poll.stop();
  });

  testWidgets('a failed question is asked again with no other ping', (tester) async {
    var asked = 0;
    final poll = build(() async {
      asked++;

      return asked < 3 ? OcptAssetRelayAnswer.failed : OcptAssetRelayAnswer.brought;
    });

    poll.ping();
    await tester.pump(const Duration(seconds: 40));

    expect(asked, 3);
    poll.stop();
  });

  testWidgets('one question at a time, the pings of meanwhile answered after it', (tester) async {
    var asked = 0;
    final answer = Completer<OcptAssetRelayAnswer>();
    final poll = build(() {
      asked++;

      return answer.future;
    });

    await pingFor(tester, const Duration(seconds: 30), poll.ping);
    expect(asked, 1);
    answer.complete(OcptAssetRelayAnswer.brought);
    await tester.pump(const Duration(seconds: 4));

    expect(asked, 2);
    poll.stop();
  });

  testWidgets('an hour of pings with one file missing among 600 costs few requests', (
    tester,
  ) async {
    final device = (await tester.runAsync(TestDevice.create))!;
    final storage = BlobMemoryStorage();
    for (var i = 0; i < 600; i++) {
      storage.blobs[TestPhoto('o$i', 'other $i').imageDigest] = TestPhoto('o$i', 'other $i').image;
    }
    final missing = TestPhoto('a1', 'cuff');
    storage.blobs[missing.imageDigest] = missing.image;
    final service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: device.database,
      projectFilePath: device.projectFilePath,
      storage: storage,
      now: tester.binding.clock.now,
    )..start();
    await tester.runAsync(() => device.addPhoto(missing, withFiles: false));
    // The first try of the thumbnail and its three retries.
    await pingFor(tester, const Duration(minutes: 1), () {});
    final gets = storage.getCount;

    await pingFor(tester, const Duration(hours: 1), () => storage.pings.add(null));

    final asked = storage.log.where((line) => line.startsWith('has:')).length;
    expect(gets, 4);
    expect(storage.getCount, gets);
    expect(asked, inInclusiveRange(10, 25));
    expect(storage.listBytes, 0);

    unawaited(service.stop());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(device.close);
  });
}
